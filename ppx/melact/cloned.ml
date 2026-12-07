open Ppxlib
open Ast_builder.Default

type given = Element | Optional

type t = {
  labels : string list;
  traced : Location.t list;
  literals : Location.t list;
  misses : (Location.t * given) list;
  checked : Location.t list;
}

let name = "melact.cloned"

(** Where an element that reaches a clone comes from. *)
type origin =
  | Label of string  (** The elements a component is given as this label. *)
  | Literal of Location.t  (** The JSX literal at this location. *)
  | Blank  (** [React.null], which [Children.map] and [toArray] skip, given where a caller's elements are checked. *)
  | Argument of int  (** The argument at this position of a function whose result a fact describes. *)
  | Called of int  (** What the function given at this position returns, called by a function a fact describes. *)

let rec bound pattern =
  match pattern.ppat_desc with
  | Ppat_var { txt; _ } -> Some txt
  | Ppat_constraint (inner, _) | Ppat_alias (inner, _) -> bound inner
  | _ -> None

let piped expression =
  match expression.pexp_desc with
  | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Lident "|."; _ }; _ }, [ (_, subject); (_, { pexp_desc = Pexp_apply (callee, given); _ }) ]) ->
      { expression with pexp_desc = Pexp_apply (callee, (Nolabel, subject) :: given) }
  | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Lident "|>"; _ }; _ }, [ (_, subject); (_, { pexp_desc = Pexp_apply (callee, given); _ }) ]) ->
      { expression with pexp_desc = Pexp_apply (callee, given @ [ (Nolabel, subject) ]) }
  | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Lident ("|." | "|>"); _ }; _ }, [ (_, subject); (_, callee) ]) ->
      { expression with pexp_desc = Pexp_apply (callee, [ (Nolabel, subject) ]) }
  | _ -> expression

(** Where the elements [expression] evaluates to come from, as syntax shows them; [sources] binds names, by the path
    they are written with, to where their elements come from. *)
let rec derived_in sources expression =
  let expression = piped expression in
  match (Melhole_compiler.Element.without_jsx expression.pexp_attributes, expression.pexp_desc) with
  | Some _, _ ->
      (* A fragment's items are reached through it, as [React.Children] and code that flattens it read them. *)
      Literal expression.pexp_loc
      :: List.concat_map (derived_in sources) (Option.value ~default:[] (Melhole_compiler.Element.list_items expression))
  | None, Pexp_ident { txt; _ } ->
      List.filter_map (fun (name, origin) -> match String.equal name (Longident.name txt) with true -> Some origin | false -> None) sources
  | None, Pexp_let (_, bindings, inner) ->
      derived_in
        (List.concat_map
           (fun binding ->
             Option.fold ~none:[]
               ~some:(fun variable -> List.map (fun origin -> (variable, origin)) (derived_in sources binding.pvb_expr))
               (bound binding.pvb_pat))
           bindings
        @ sources)
        inner
  | None, (Pexp_constraint (inner, _) | Pexp_sequence (_, inner)) -> derived_in sources inner
  | None, Pexp_function (_, _, Pfunction_body inner) -> derived_in sources inner
  | None, Pexp_function (_, _, Pfunction_cases (cases, _, _)) -> List.concat_map (fun case -> derived_in sources case.pc_rhs) cases
  | None, Pexp_apply (callee, arguments) ->
      (* A function bound by [let] is bound to what it returns, which a call of it gives. *)
      (match callee.pexp_desc with Pexp_ident _ -> derived_in sources callee | _ -> [])
      @ List.concat_map (fun (_, argument) -> derived_in sources argument) arguments
  | None, Pexp_match (_, cases) -> List.concat_map (fun case -> derived_in sources case.pc_rhs) cases
  | None, Pexp_ifthenelse (_, yes, no) -> derived_in sources yes @ Option.fold ~none:[] ~some:(derived_in sources) no
  | None, _ -> []

let reached ~of_component sources expression =
  let found = ref [] in
  let rec walk sources expression =
    let expression = piped expression in
    let bind variable origins = List.map (fun origin -> (variable, origin)) origins in
    let derived expression = derived_in sources expression in
    let reach item = match derived item with [] -> walk sources item | origins -> found := origins @ !found in
    match expression.pexp_desc with
    | Pexp_let (_, bindings, rest) ->
        List.iter (fun binding -> walk sources binding.pvb_expr) bindings;
        walk
          (List.concat_map
             (fun binding -> Option.fold ~none:[] ~some:(fun variable -> bind variable (derived binding.pvb_expr)) (bound binding.pvb_pat))
             bindings
          @ sources)
          rest
    | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (Lident "React", "cloneElement"); _ }; _ }, (_, element) :: rest) ->
        reach element;
        List.iter (fun (_, argument) -> walk sources argument) rest
    | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (path, "createElement"); _ }; _ }, arguments)
      when Option.is_some (Melhole_compiler.Element.without_jsx expression.pexp_attributes) ->
        let cloned = of_component (Ldot (path, "makeProps")) in
        List.iter
          (fun (label, value) ->
            match label with
            | (Labelled given | Optional given) when List.mem given cloned ->
                List.iter reach (Option.value ~default:[ value ] (Melhole_compiler.Element.list_items value))
            | Labelled _ | Optional _ | Nolabel -> walk sources value)
          arguments
    | Pexp_apply (callee, arguments) ->
        let origins = List.concat_map (fun (_, argument) -> match argument.pexp_desc with Pexp_function _ -> [] | _ -> derived argument) arguments in
        let rec parameters lambda =
          match lambda.pexp_desc with
          | Pexp_function (given, _, body) ->
              List.filter_map
                (fun parameter -> match parameter.pparam_desc with Pparam_val (_, _, pattern) -> bound pattern | Pparam_newtype _ -> None)
                given
              @ (match body with Pfunction_body inner -> parameters inner | Pfunction_cases _ -> [])
          | _ -> []
        in
        walk sources callee;
        List.iter
          (fun (_, argument) ->
            match (argument.pexp_desc, origins) with
            | Pexp_function _, _ :: _ -> walk (List.concat_map (fun variable -> bind variable origins) (parameters argument) @ sources) argument
            | _, ([] | _ :: _) -> walk sources argument)
          arguments
    | _ ->
        let first = ref `First in
        (object
           inherit Ast_traverse.iter as super

           method! expression inner =
             match !first with
             | `First ->
                 first := `Inside;
                 super#expression inner
             | `Inside -> walk sources inner
        end)
          #expression
          expression
  in
  walk sources expression;
  !found

(** Which literals and labels the untyped pass nominates in the file being rewritten. *)
type nomination =
  | Traced_literals  (** Those the untyped trace sees reach a clone. *)
  | Every_literal  (** Every literal written as a value and every label of the file's components: the file clones, or gives
                       elements to something that does, and the may-analysis can follow them where syntax cannot. *)

let nominating = ref Traced_literals
let components = ref []

(** The literals the untyped trace of the whole file sees reach a clone under [Traced_literals], before the rewrite:
    there it follows a call of a function the file binds earlier into the literals the function returns, which the
    rewrite of the call's own binding comes too late to nominate. *)
let reaching = ref []

let candidates ~of_component expression =
  let rec split expression =
    match expression.pexp_desc with
    | Pexp_function (given, _, Pfunction_body inner) ->
        let more, body = split inner in
        ( List.filter_map
            (fun parameter ->
              match parameter.pparam_desc with
              | Pparam_val ((Labelled label | Optional label), _, pattern) -> Option.map (fun variable -> (variable, Label label)) (bound pattern)
              | Pparam_val (Nolabel, _, _) | Pparam_newtype _ -> None)
            given
          @ more,
          body )
    | Pexp_constraint (inner, _) -> split inner
    | _ -> ([], expression)
  in
  let parameters, body = split expression in
  List.sort_uniq String.compare
    (List.filter_map (fun origin -> match origin with Label label -> Some label | Literal _ | Blank | Argument _ | Called _ -> None) (reached ~of_component parameters body)
    @ match !nominating with
      | Traced_literals -> []
      | Every_literal -> List.filter_map (fun (_, origin) -> match origin with Label label -> Some label | Literal _ | Blank | Argument _ | Called _ -> None) parameters)

let literals ~of_component bindings =
  let written = ref [] in
  (* A literal written as a value: not what a component renders or a literal holds as a child or a prop, directly or
     as a branch, which only the page reads. *)
  let rec visit position expression =
    match (Melhole_compiler.Element.without_jsx expression.pexp_attributes, expression.pexp_desc, position) with
    | Some _, Pexp_apply (_, arguments), (`Value | `Rendered) ->
        (match position with `Value -> written := expression.pexp_loc :: !written | `Rendered -> ());
        List.iter
          (fun (_, argument) -> List.iter (visit `Rendered) (Option.value ~default:[ argument ] (Melhole_compiler.Element.list_items argument)))
          arguments
    | Some _, _, (`Value | `Rendered) -> List.iter (visit `Rendered) (Option.value ~default:[] (Melhole_compiler.Element.list_items expression))
    | None, Pexp_function (_, _, Pfunction_body body), `Rendered -> visit `Rendered body
    | None, Pexp_function (_, _, Pfunction_cases (cases, _, _)), `Rendered -> List.iter (fun case -> visit `Rendered case.pc_rhs) cases
    | None, (Pexp_constraint (inner, _) | Pexp_sequence (_, inner) | Pexp_let (_, _, inner)), `Rendered -> (
        visit `Rendered inner;
        match expression.pexp_desc with
        | Pexp_sequence (first, _) -> visit `Value first
        | Pexp_let (_, bindings, _) -> List.iter (fun binding -> visit `Value binding.pvb_expr) bindings
        | _ -> ())
    | None, Pexp_ifthenelse (condition, yes, no), `Rendered ->
        visit `Value condition;
        List.iter (visit `Rendered) (yes :: Option.to_list no)
    | None, Pexp_match (scrutinee, cases), `Rendered ->
        visit `Value scrutinee;
        List.iter (fun case -> visit `Rendered case.pc_rhs) cases
    | None, _, (`Value | `Rendered) ->
        let first = ref `First in
        (object
           inherit Ast_traverse.iter as super

           method! expression inner =
             match !first with
             | `First ->
                 first := `Inside;
                 super#expression inner
             | `Inside -> visit `Value inner
        end)
          #expression
          expression
  in
  (match !nominating with
  | Traced_literals -> ()
  | Every_literal ->
      List.iter
        (fun binding ->
          (* A component's [makeProps], built from a binding whose literals were nominated when it was visited. *)
          match
            ( List.exists (fun attribute -> String.equal attribute.attr_name.txt "react.component") binding.pvb_attributes,
              binding.pvb_pat.ppat_desc )
          with
          | true, _ -> visit `Rendered binding.pvb_expr
          | false, Ppat_var { txt; _ }
            when List.exists (fun (at, props) -> Location.compare at binding.pvb_loc = 0 && String.equal props txt) !components ->
              ()
          | false, _ -> visit `Value binding.pvb_expr)
        bindings);
  List.concat_map
    (fun binding ->
      List.filter_map (fun origin -> match origin with Literal at -> Some at | Label _ | Blank | Argument _ | Called _ -> None) (reached ~of_component [] binding.pvb_expr))
    bindings
  @ !written
  @ List.filter
      (fun (at : Location.t) ->
        List.exists
          (fun binding ->
            String.equal at.loc_start.pos_fname binding.pvb_loc.loc_start.pos_fname
            && binding.pvb_loc.loc_start.pos_cnum <= at.loc_start.pos_cnum
            && at.loc_end.pos_cnum <= binding.pvb_loc.loc_end.pos_cnum)
          bindings)
      !reaching

let element_kind env type_expr =
  let rec kind answer =
    match Melhole_typed.Answer.view answer with
    | Melhole_typed.Answer.Named { path = "React.element"; arguments = []; _ } -> `Element
    | Melhole_typed.Answer.Named { path = "array" | "list"; arguments = [ item ]; _ } -> (
        match kind item with `Element | `Elements -> `Elements | `Other -> `Other)
    | Melhole_typed.Answer.Named _ | Melhole_typed.Answer.Function _ | Melhole_typed.Answer.Js_object _ | Melhole_typed.Answer.Object _
    | Melhole_typed.Answer.Other ->
        `Other
  in
  kind (Melhole_typed.Answer.make env type_expr)

let of_attributes (attributes : Ocaml_common.Typedtree.attributes) =
  let rec strings expression =
    match expression.pexp_desc with
    | Pexp_construct ({ txt = Lident "[]"; _ }, None) -> Some []
    | Pexp_construct ({ txt = Lident "::"; _ }, Some { pexp_desc = Pexp_tuple [ { pexp_desc = Pexp_constant (Pconst_string (label, _, _)); _ }; rest ]; _ }) ->
        Option.map (List.cons label) (strings rest)
    | _ -> None
  in
  List.find_map
    (fun (attribute : Ocaml_common.Typedtree.attribute) ->
      match (attribute.attr_name.txt, attribute.attr_payload) with
      | found, PStr payload when String.equal found name -> (
          match Ppxlib_ast.Selected_ast.of_ocaml Structure payload with
          | [ { pstr_desc = Pstr_eval (labels, _); _ } ] -> strings labels
          | _ -> None
          | exception _ -> None)
      | _ -> None)
    attributes

let elements sources (pattern : Ocaml_common.Typedtree.pattern) origins =
  let open Ocaml_common in
  List.concat_map
    (fun (ident, _, type_expr, _) ->
      match element_kind pattern.pat_env type_expr with
      | `Element | `Elements -> List.map (fun origin -> (ident, origin)) origins
      | `Other -> [])
    (Typedtree.pat_bound_idents_full pattern)
  @ sources


let given arguments =
  List.filter_map (fun (label, argument) -> match argument with Ocaml_common.Typedtree.Arg value -> Some (label, value) | Ocaml_common.Typedtree.Omitted () -> None) arguments

let rec flat (expression : Ocaml_common.Typedtree.expression) =
  let open Ocaml_common in
  match expression.exp_desc with
  | Texp_apply ({ exp_desc = Texp_apply _; _ } as inner, outer) -> (
      match (flat inner).Typedtree.exp_desc with
      | Texp_apply (callee, first) -> { expression with Typedtree.exp_desc = Texp_apply (callee, first @ outer) }
      | _ -> expression)
  | _ -> expression

let rec memoized (expression : Ocaml_common.Typedtree.expression) =
  let open Ocaml_common in
  match expression.exp_desc with
  | Texp_let (_, _, body) -> memoized body
  | Texp_match (_, cases, _, _) ->
      List.find_map
        (fun (case : Typedtree.computation Typedtree.case) ->
          match case.c_rhs.exp_desc with
          | Texp_apply ({ exp_desc = Texp_ident (path, _, _); exp_env; _ }, arguments)
            when String.equal (Reach.value_name exp_env path) "Melact_runtime.Memo.store" -> (
              match given arguments with [ _; _; _; (_, value) ] -> Some value | _ -> None)
          | _ -> None)
        cases
  | _ -> None

(** What a function written where a [let] binds it returns, through the cell that keeps the function. *)
let rec returned_by (expression : Ocaml_common.Typedtree.expression) =
  match expression.exp_desc with
  | Texp_function (_, Tfunction_body body) -> Some (Option.value ~default:body (returned_by body))
  | Texp_function (_, Tfunction_cases _) -> None
  | _ -> Option.bind (memoized expression) returned_by

(** [sources] with what a [let] binds: a name bound to a function, to where what it returns comes from, and the
    elements of any other pattern, to where its value comes from. *)
let bound_in ~derived sources (binding : Ocaml_common.Typedtree.value_binding) =
  match (binding.vb_pat.pat_desc, returned_by binding.vb_expr) with
  | Tpat_var (ident, _, _), Some result ->
      Option.fold ~none:sources ~some:(fun origins -> List.map (fun origin -> (ident, origin)) origins @ sources) (derived result)
  | _, (Some _ | None) -> Option.fold ~none:sources ~some:(elements sources binding.vb_pat) (derived binding.vb_expr)

let rec derivation ~passes ~blank sources (expression : Ocaml_common.Typedtree.expression) =
  let open Ocaml_common in
  let derived_in = derivation ~passes ~blank in
  let derived = derived_in sources in
  let expression = flat expression in
  let every branches =
    List.fold_left (fun all branch -> Option.bind all (fun all -> Option.map (fun more -> all @ more) (derived branch))) (Some []) branches
  in
  let called ident =
    Option.bind
      (List.fold_left
         (fun all (bound, origin) ->
           Option.bind all (fun all ->
               match (Ident.same bound ident, origin, blank) with
               | false, _, _ -> Some all
               | true, Argument at, _ -> Some (Called at :: all)
               (* A function bound by [let] is bound to what it returns. *)
               | true, (Label _ | Literal _), _ | true, Blank, `Clonable -> Some (origin :: all)
               | true, Blank, `Unknown | true, Called _, _ -> None))
         (Some []) sources)
      (fun found -> match found with [] -> None | _ :: _ -> Some found)
  in
  match expression.exp_desc with
  | Texp_apply ({ exp_desc = Texp_ident (Path.Pident ident, _, _); _ }, _) when List.exists (fun (bound, _) -> Ident.same bound ident) sources -> called ident
  | Texp_ident (Path.Pident ident, _, _) -> (
      match List.filter_map (fun (bound, origin) -> match Ident.same bound ident with true -> Some origin | false -> None) sources with
      | [] -> None
      | origins -> (
          match blank with
          | `Clonable -> Some origins
          | `Unknown ->
              List.fold_left
                (fun all origin ->
                  Option.bind all (fun all -> match origin with Blank -> None | Label _ | Literal _ | Argument _ | Called _ -> Some (origin :: all)))
                (Some []) origins))
  | Texp_ident (path, _, _) when String.equal (Reach.value_name expression.exp_env path) "React.null" -> (
      match blank with `Clonable -> Some [ Blank ] | `Unknown -> None)
  | Texp_let (_, bindings, body) ->
      derived_in (List.fold_left (bound_in ~derived) sources bindings) body
  | Texp_sequence (_, body) -> derived body
  | Texp_ifthenelse (_, yes, Some no) -> every [ yes; no ]
  | Texp_match _ when Option.is_some (memoized expression) -> Option.bind (memoized expression) derived
  | Texp_match (_, cases, _, _) -> every (List.map (fun (case : Typedtree.computation Typedtree.case) -> case.c_rhs) cases)
  | Texp_apply ({ exp_desc = Texp_ident (path, _, description); exp_env; _ }, arguments) -> (
      match (Reach.value_name exp_env path, List.map snd (given arguments)) with
      | "React.clonable", _ -> Some [ Literal expression.exp_loc ]
      | ( "React.Children.only" | "React.Children.toArray" | "Stdlib.Array.get" | "Stdlib.Array.unsafe_get" | "Stdlib.List.hd" | "Stdlib.List.nth"
        | "Stdlib.Option.get" | "Belt_Array.getExn" | "Belt_Array.getUnsafe" | "Belt_List.headExn" | "Belt_List.getExn" | "Belt_Array.keep"
        | "Belt_Array.keepWithIndex" | "Belt_Array.slice" | "Belt_Array.sliceToEnd" | "Belt_Array.reverse" | "Belt_List.keep" | "Belt_List.toArray"
        | "Belt_List.fromArray" | "Belt_List.reverse" | "Js_array.copy" | "Stdlib.Array.of_list" | "Stdlib.Array.to_list" | "Stdlib.Array.sub" | "Stdlib.Array.copy" | "Stdlib.List.rev"
        | "Stdlib.List.tl" ),
        given :: _ ->
          derived given
      | ("Stdlib.List.filter" | "Stdlib.List.filteri" | "Js_array.filter" | "Js_array.filteri" | "Js_array.slice"), (_ :: _ as all) ->
          derived (List.nth all (List.length all - 1))
      | ("Stdlib.|>" | "|."), [ given; _ ] | "React.cloneElement", given :: _ -> derived given
      | _ ->
          Option.bind (passes description) (fun fact ->
              List.fold_left
                (fun all origin ->
                  Option.bind all (fun all ->
                      Option.map
                        (fun more -> all @ more)
                        (match origin with
                        | Argument at ->
                            Option.bind (List.nth_opt arguments at) (fun (_, argument) ->
                                match argument with Typedtree.Arg value -> derived value | Typedtree.Omitted () -> None)
                        | Called at ->
                            Option.bind (List.nth_opt arguments at) (fun (_, argument) ->
                                match argument with
                                | Typedtree.Arg { exp_desc = Texp_function (_, Tfunction_body body); _ } -> derived body
                                | Typedtree.Arg { exp_desc = Texp_function (_, Tfunction_cases { cases; _ }); _ } ->
                                    every (List.map (fun (case : Typedtree.value Typedtree.case) -> case.c_rhs) cases)
                                | Typedtree.Arg { exp_desc = Texp_ident (Path.Pident ident, _, _); _ } -> called ident
                                | Typedtree.Arg _ | Typedtree.Omitted () -> None)
                        | Blank -> ( match blank with `Clonable -> Some [ Blank ] | `Unknown -> None)
                        | Label _ | Literal _ -> None)))
                (Some []) fact))
  | Texp_construct (_, constructor, held) -> (
      match Types.get_desc constructor.cstr_res with
      (* An option's elements are those it holds: none in the [None] the compiler gives an optional label left out. *)
      | Types.Tconstr (path, _, _) when Path.same path Predef.path_option -> every held
      | _ -> None)
  | _ -> None

let traced ~known ~passes ~seeded (expression : Ocaml_common.Typedtree.expression) =
  let open Ocaml_common in
  let found = ref [] and calls = ref [] and misses = ref [] and checked = ref [] in
  let rec walk sources (expression : Typedtree.expression) =
    let derived expression = derivation ~passes ~blank:`Unknown sources expression in
    let inside (expression : Typedtree.expression) =
      let iterator = { Tast_iterator.default_iterator with expr = (fun _ inner -> walk sources inner) } in
      Tast_iterator.default_iterator.expr iterator expression
    in
    let expression = flat expression in
    match expression.exp_desc with
    | Texp_let (_, bindings, body) ->
        List.iter (fun (binding : Typedtree.value_binding) -> walk sources binding.vb_expr) bindings;
        walk (List.fold_left (bound_in ~derived:(derivation ~passes ~blank:`Clonable sources)) sources bindings) body
    | Texp_match (scrutinee, cases, _, _) ->
        walk sources scrutinee;
        List.iter
          (fun (case : Typedtree.computation Typedtree.case) ->
            let sources =
              match (derived scrutinee, Typedtree.split_pattern case.c_lhs) with
              | Some origins, (Some value, _) -> elements sources value origins
              | Some _, (None, _) | None, _ -> sources
            in
            Option.iter (walk sources) case.c_guard;
            walk sources case.c_rhs)
          cases
    | Texp_apply (({ exp_desc = Texp_ident (path, _, _); exp_env; _ } as callee), arguments) -> (
        let callee, arguments =
          match (Reach.value_name exp_env path, given arguments) with
          | ("Stdlib.|>" | "|."), [ (_, subject); (_, { exp_desc = Texp_apply (inner, more); _ }) ] -> (inner, given more @ [ (Asttypes.Nolabel, subject) ])
          | _, plain -> (callee, plain)
        in
        let name, cloned =
          match callee.exp_desc with Texp_ident (path, _, description) -> (Reach.value_name callee.exp_env path, known description) | _ -> ("", [])
        in
        match (name, arguments) with
        | "React.cloneElement", (_, element) :: rest ->
            Option.fold ~none:(walk sources element)
              ~some:(fun origins ->
                found := origins @ !found;
                calls := expression.exp_loc :: !calls)
              (derived element);
            List.iter (fun (_, argument) -> walk sources argument) rest
        | _ ->
            let source = List.find_map (fun (_, argument) -> derived argument) arguments in
            List.iter
              (fun (label, (argument : Typedtree.expression)) ->
                match label with
                | (Asttypes.Labelled forwarded | Asttypes.Optional forwarded) when List.mem forwarded cloned ->
                    (* An option is told by what it holds: the element in a [Some], the one the compiler makes for
                       [~label] given to an optional label included, which shares that element's location; nothing in
                       [None]. Only an option the scan cannot open is given as one. *)
                    let rec held (item : Typedtree.expression) =
                      match (item.exp_desc, Types.get_desc (Ctype.expand_head_opt item.exp_env item.exp_type)) with
                      | Texp_construct (_, _, inner), Types.Tconstr (path, _, _) when Path.same path Predef.path_option ->
                          List.concat_map held inner
                      | _, Types.Tconstr (path, _, _) when Path.same path Predef.path_option -> [ (item, Optional) ]
                      | _, _ -> [ (item, Element) ]
                    in
                    List.iter
                      (fun ((item : Typedtree.expression), given) ->
                        (* Every memoized element shares the location of its cell; it is told by what is stored. *)
                        let at = Option.fold ~none:item.exp_loc ~some:(fun (stored : Typedtree.expression) -> stored.exp_loc) (memoized item) in
                        Option.fold
                          ~none:(misses := (at, given) :: !misses)
                          ~some:(fun origins ->
                            checked := at :: !checked;
                            found := origins @ !found)
                          (derivation ~passes ~blank:`Clonable sources item))
                      (List.concat_map held (Reach.items argument));
                    walk sources argument
                | _ -> (
                    match (source, argument.exp_desc) with
                    | Some origins, Texp_function _ ->
                        let rec parameters (lambda : Typedtree.expression) =
                          match lambda.exp_desc with
                          | Texp_function (given, Tfunction_body body) -> given @ parameters body
                          | Texp_function (given, Tfunction_cases _) -> given
                          | _ -> []
                        in
                        walk
                          (List.fold_left
                             (fun sources (parameter : Typedtree.function_param) ->
                               match parameter.fp_kind with
                               | Tparam_pat pattern | Tparam_optional_default (pattern, _) -> elements sources pattern origins)
                             sources (parameters argument))
                          argument
                    | (Some _ | None), _ -> walk sources argument))
              arguments)
    | _ -> inside expression
  in
  let rec parameters sources (expression : Typedtree.expression) =
    match expression.exp_desc with
    | Texp_function (given, Tfunction_body body) ->
        parameters
          (List.fold_left
             (fun sources (parameter : Typedtree.function_param) ->
               match (parameter.fp_arg_label, parameter.fp_kind) with
               | (Asttypes.Labelled label | Asttypes.Optional label), (Tparam_pat pattern | Tparam_optional_default (pattern, _)) ->
                   elements sources pattern [ Label label ]
               | Asttypes.Nolabel, _ -> sources)
             sources given)
          body
    | _ -> walk sources expression
  in
  (match seeded with `Labels -> parameters [] expression | `Unseeded -> walk [] expression);
  {
    labels = List.sort_uniq String.compare (List.filter_map (fun origin -> match origin with Label label -> Some label | Literal _ | Blank | Argument _ | Called _ -> None) !found);
    traced = !calls;
    literals = List.filter_map (fun origin -> match origin with Literal at -> Some at | Label _ | Blank | Argument _ | Called _ -> None) !found;
    misses = !misses;
    checked = !checked;
  }

let returned ~passes (expression : Ocaml_common.Typedtree.expression) =
  let open Ocaml_common in
  let rec parameters (expression : Typedtree.expression) =
    match expression.exp_desc with
    | Texp_function (given, Tfunction_body body) ->
        let more, inner = parameters body in
        (given @ more, inner)
    | _ -> ([], expression)
  in
  match parameters expression with
  (* A value bound to another value returns what that value returns. *)
  | [], { exp_desc = Texp_ident (_, _, description); _ } -> passes description
  | [], _ -> None
  | given, body ->
      Option.bind
        (derivation ~passes ~blank:`Clonable
           (List.concat
              (List.mapi
                 (fun at (parameter : Typedtree.function_param) ->
                   match parameter.fp_kind with
                   | Tparam_pat { pat_desc = Tpat_var (ident, _, _); _ } -> [ (ident, Argument at) ]
                   | Tparam_pat _ | Tparam_optional_default _ -> [])
                 given))
           body)
        (fun origins ->
          match
            ( List.for_all (fun origin -> match origin with Argument _ | Called _ | Blank -> true | Label _ | Literal _ -> false) origins,
              List.exists (fun origin -> match origin with Argument _ | Called _ -> true | Label _ | Literal _ | Blank -> false) origins )
          with
          | true, true -> Some (List.sort_uniq compare origins)
          | (true | false), (true | false) -> None)

let fact ~loc labels = attribute ~loc ~name:{ loc; txt = name } ~payload:(PStr [ pstr_eval ~loc (elist ~loc (List.map (estring ~loc) labels)) [] ])

let passes_name = "melact.passes"

let passes_fact ~loc origins =
  attribute ~loc ~name:{ loc; txt = passes_name }
    ~payload:
      (PStr
         [
           pstr_eval ~loc
             (elist ~loc
                (List.filter_map
                   (fun origin ->
                     match origin with
                     | Argument at -> Some (eint ~loc at)
                     | Called at -> Some (eapply ~loc (evar ~loc "called") [ eint ~loc at ])
                     | Blank -> Some (evar ~loc "null")
                     | Label _ | Literal _ -> None)
                   origins))
             [];
         ])

let passes_of (attributes : Ocaml_common.Typedtree.attributes) =
  let rec origins expression =
    match expression.pexp_desc with
    | Pexp_construct ({ txt = Lident "[]"; _ }, None) -> Some []
    | Pexp_construct ({ txt = Lident "::"; _ }, Some { pexp_desc = Pexp_tuple [ item; rest ]; _ }) ->
        Option.bind
          (match item.pexp_desc with
          | Pexp_constant (Pconst_integer (at, None)) -> Option.map (fun at -> Argument at) (int_of_string_opt at)
          | Pexp_ident { txt = Lident "null"; _ } -> Some Blank
          | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Lident "called"; _ }; _ }, [ (Nolabel, { pexp_desc = Pexp_constant (Pconst_integer (at, None)); _ }) ]) ->
              Option.map (fun at -> Called at) (int_of_string_opt at)
          | _ -> None)
          (fun origin -> Option.map (List.cons origin) (origins rest))
    | _ -> None
  in
  List.find_map
    (fun (attribute : Ocaml_common.Typedtree.attribute) ->
      match (attribute.attr_name.txt, attribute.attr_payload) with
      | found, PStr payload when String.equal found passes_name -> (
          match Ppxlib_ast.Selected_ast.of_ocaml Structure payload with
          | [ { pstr_desc = Pstr_eval (listed, _); _ } ] -> origins listed
          | _ -> None
          | exception _ -> None)
      | _ -> None)
    attributes

let environment = lazy (match Ocaml_common.Compmisc.initial_env () with environment -> Some environment | exception _ -> None)

let described names =
  Option.bind (Ocaml_common.Longident.unflatten names) (fun lid ->
      Option.bind (Lazy.force environment) (fun environment ->
          match Ocaml_common.Env.lookup_value ~use:false ~loc:Ocaml_common.Location.none lid environment with
          | exception _ -> None
          | _, description -> Some description))

let imported path =
  Option.value ~default:[]
    (Option.bind (described (Longident.flatten_exn path)) (fun description -> of_attributes description.val_attributes))

let nominate ~props structure =
  let seen = Hashtbl.create 16 and found = ref Traced_literals in
  let cloning path =
    let names = Longident.flatten_exn path in
    match Hashtbl.find_opt seen names with
    | Some known -> known
    | None ->
        let known =
          match described names with
          | None -> Traced_literals
          | Some description -> (
              match
                List.exists (fun (flow : Reach.flow) -> match flow.target with Into_clone -> true | Into _ | Into_result -> false)
                  (Option.value ~default:[] (Reach.of_attributes description.val_attributes))
              with
              | true -> Every_literal
              | false -> Traced_literals)
        in
        Hashtbl.replace seen names known;
        known
  in
  (object
     inherit Ast_traverse.iter as super

     method! expression expression =
       (match expression.pexp_desc with
       | Pexp_ident { txt; _ } when String.equal (Longident.last_exn txt) "cloneElement" -> found := Every_literal
       | Pexp_ident { txt = Ldot _ as txt; _ } -> (
           match cloning txt with Every_literal -> found := Every_literal | Traced_literals -> ())
       | _ -> ());
       super#expression expression
  end)
    #structure structure;
  nominating := !found;
  reaching :=
    match !found with
    | Every_literal -> []
    | Traced_literals ->
        let cloning = ref [] and nominated = ref [] in
        let of_component builder = Option.value ~default:(imported builder) (List.assoc_opt (Longident.name builder) !cloning) in
        (* What the items of [structure] bind, under [outer]: each function, by the path it is called by after them, to
           where the elements it returns come from. *)
        let rec bound_by modules outer structure =
          List.fold_left
            (fun own item ->
              let shadowing entries = entries @ List.filter (fun (called, _) -> not (List.mem_assoc called entries)) own in
              let sources = own @ List.filter (fun (called, _) -> not (List.mem_assoc called own)) outer in
              match item.pstr_desc with
              | Pstr_value (_, bindings) ->
                  List.iter
                    (fun binding ->
                      nominated :=
                        List.filter_map
                          (fun origin -> match origin with Literal at -> Some at | Label _ | Blank | Argument _ | Called _ -> None)
                          (reached ~of_component sources binding.pvb_expr)
                        @ !nominated;
                      match
                        ( List.exists (fun attribute -> String.equal attribute.attr_name.txt "react.component") binding.pvb_attributes,
                          bound binding.pvb_pat )
                      with
                      | true, Some name -> (
                          match candidates ~of_component binding.pvb_expr with
                          | [] -> ()
                          | labels ->
                              cloning :=
                                List.map
                                  (fun prefix -> (String.concat "." (prefix @ [ props name ]), labels))
                                  (List.init (List.length modules + 1) (fun taken -> List.rev (List.filteri (fun index _ -> index < taken) modules)))
                                @ !cloning)
                      | true, None | false, (Some _ | None) -> ())
                    bindings;
                  shadowing
                    (List.concat_map
                       (fun binding ->
                         match (binding.pvb_expr.pexp_desc, bound binding.pvb_pat) with
                         | (Pexp_function _ | Pexp_constraint ({ pexp_desc = Pexp_function _; _ }, _)), Some name ->
                             List.map (fun origin -> (name, origin)) (derived_in sources binding.pvb_expr)
                         | _, (Some _ | None) -> [])
                       bindings)
              | Pstr_module { pmb_name = { txt = Some name; _ }; pmb_expr; _ } ->
                  let rec inside expression =
                    match expression.pmod_desc with
                    | Pmod_structure structure -> bound_by (name :: modules) sources structure
                    | Pmod_constraint (expression, _) -> inside expression
                    | _ -> []
                  in
                  shadowing (List.map (fun (called, origin) -> (name ^ "." ^ called, origin)) (inside pmb_expr))
              | _ -> own)
            [] structure
        in
        ignore (bound_by [] [] structure);
        !nominated

let declared binding =
  match binding.pvb_pat.ppat_desc with
  | Ppat_var _ ->
      let facts, rest =
        List.partition
          (fun attribute -> String.equal attribute.attr_name.txt passes_name || String.equal attribute.attr_name.txt Reach.name)
          binding.pvb_attributes
      in
      { binding with pvb_attributes = rest; pvb_pat = { binding.pvb_pat with ppat_attributes = facts @ binding.pvb_pat.ppat_attributes } }
  | _ -> binding

let labels_in found (description : Ocaml_common.Types.value_description) =
  Option.value ~default:[]
    (Option.fold
       ~none:(List.find_map (fun (_, at, scan) -> match Location.compare at description.val_loc with 0 -> Some scan.labels | _ -> None) found)
       ~some:Option.some (of_attributes description.val_attributes))

(** Both analyses of a typed file. *)
type scan = {
  found : (Location.t * Location.t * t) list;
  whole : t;
  helpers : (Location.t * origin list) list;
  reached : Reach.t;
  more : Ocaml_common.Types.value_description -> string list;
      (** The labels the may-analysis adds to a component of this file. *)
  aliases : (Location.t * string list) list;
      (** By the location of its name, a value of a structure bound to another whose fact clones labels: those labels,
          which it carries to the [.cmi] as the value it names does. *)
}

let scanned =
  let cached = ref None in
  fun file ->
    match !cached with
    | Some (seen, found) when seen == file -> found
    | Some _ | None ->
        let typed = Melhole_typed.File.typed file in
        let helpers = ref [] in
        let passes (description : Ocaml_common.Types.value_description) =
          Option.fold
            ~none:(List.find_map (fun (at, fact) -> match Location.compare at description.val_loc with 0 -> Some fact | _ -> None) !helpers)
            ~some:Option.some (passes_of description.val_attributes)
        in
        let functions =
          {
            Ocaml_common.Tast_iterator.default_iterator with
            structure_item =
              (fun self (item : Ocaml_common.Typedtree.structure_item) ->
                (match item.str_desc with
                | Tstr_value (_, bindings) ->
                    List.iter
                      (fun (binding : Ocaml_common.Typedtree.value_binding) ->
                        match binding.vb_pat.pat_desc with
                        | Tpat_var (_, name, _) -> Option.iter (fun fact -> helpers := (name.loc, fact) :: !helpers) (returned ~passes binding.vb_expr)
                        | _ -> ())
                      bindings
                | _ -> ());
                Ocaml_common.Tast_iterator.default_iterator.structure_item self item);
          }
        in
        functions.structure functions typed;
        (* The exact trace of every component and every expression, knowing [more] labels cloned beside those found. *)
        let exact more =
          let found = ref [] in
          let known description = labels_in !found description @ more description in
          let iterator =
            {
              Ocaml_common.Tast_iterator.default_iterator with
              value_binding =
                (fun self (binding : Ocaml_common.Typedtree.value_binding) ->
                  (match binding.vb_pat.pat_desc with
                  | Ocaml_common.Typedtree.Tpat_var (ident, _, _)
                    when List.exists
                           (fun (at, props) -> Location.compare at binding.vb_loc = 0 && String.equal props (Ocaml_common.Ident.name ident))
                           !components ->
                      found := (binding.vb_loc, binding.vb_pat.pat_loc, traced ~known ~passes ~seeded:`Labels binding.vb_expr) :: !found
                  | _ -> ());
                  Ocaml_common.Tast_iterator.default_iterator.value_binding self binding);
            }
          in
          iterator.structure iterator typed;
          let loose = ref [] in
          let everywhere =
            { Ocaml_common.Tast_iterator.default_iterator with expr = (fun _ expression -> loose := traced ~known ~passes ~seeded:`Unseeded expression :: !loose) }
          in
          everywhere.structure everywhere typed;
          (!found, List.map (fun (_, _, scan) -> scan) !found @ !loose)
        in
        let first, scans = exact (fun _ -> []) in
        let reached =
          Reach.analyse
            ~passes:(fun description ->
              Option.map
                (List.filter_map (fun origin ->
                     match origin with
                     | Argument at | Called at -> Some { Reach.source = Given at; target = Into_result }
                     | Blank -> Some { Reach.source = Null; target = Into_result }
                     | Label _ | Literal _ -> None))
                (passes description))
            ~cloned:(labels_in first)
            ~interface:
              (let written = ref None in
               let iterator =
                 {
                   Ocaml_common.Tast_iterator.default_iterator with
                   expr =
                     (fun self (expression : Ocaml_common.Typedtree.expression) ->
                       match (!written, String.equal expression.exp_loc.loc_start.pos_fname Location.none.loc_start.pos_fname) with
                       | None, false -> written := Some expression.exp_loc.loc_start.pos_fname
                       | Some _, (true | false) | None, true -> Ocaml_common.Tast_iterator.default_iterator.expr self expression);
                 }
               in
               iterator.structure iterator typed;
               fun path ->
                 Option.bind !written (fun file ->
                     described (String.capitalize_ascii (Filename.remove_extension (Filename.basename file)) :: path)))
            ~components:!components
            ~traced:(List.concat_map (fun scan -> scan.traced) scans)
            ~checked:(List.concat_map (fun scan -> scan.checked) scans) typed
        in
        let more (description : Ocaml_common.Types.value_description) =
          List.concat_map (fun (at, labels) -> match Location.compare at description.val_loc with 0 -> labels | _ -> []) reached.labels
        in
        let found, scans = match reached.labels with [] -> (first, scans) | _ :: _ -> exact more in
        let whole =
          {
            labels = List.sort_uniq String.compare (List.concat_map (fun scan -> scan.labels) scans);
            traced = List.concat_map (fun scan -> scan.traced) scans;
            literals = List.concat_map (fun scan -> scan.literals) scans;
            misses =
              (let checked = List.concat_map (fun scan -> scan.checked) scans in
               (* An element the exact trace cannot see is not reported where the may-analysis finds every element that
                  may be it clonable. *)
               List.sort_uniq
                 (fun (one, _) (other, _) -> Location.compare one other)
                 (List.filter
                    (fun (at, _) -> not (List.exists (fun seen -> Location.compare seen at = 0) (checked @ reached.accepted)))
                    (List.concat_map (fun scan -> scan.misses) scans)));
            checked = List.concat_map (fun scan -> scan.checked) scans;
          }
        in
        let aliases = ref [] in
        let bound =
          {
            Ocaml_common.Tast_iterator.default_iterator with
            structure_item =
              (fun self (item : Ocaml_common.Typedtree.structure_item) ->
                (match item.str_desc with
                | Tstr_value (_, bindings) ->
                    List.iter
                      (fun (binding : Ocaml_common.Typedtree.value_binding) ->
                        match (binding.vb_pat.pat_desc, binding.vb_expr.exp_desc) with
                        | Tpat_var (_, name, _), Texp_ident (_, _, description) -> (
                            match List.sort_uniq String.compare (labels_in found description @ more description) with
                            | [] -> ()
                            | labels -> aliases := (name.loc, labels) :: !aliases)
                        | _ -> ())
                      bindings
                | _ -> ());
                Ocaml_common.Tast_iterator.default_iterator.structure_item self item);
          }
        in
        bound.structure bound typed;
        let scan = { found; whole; helpers = !helpers; reached; more; aliases = !aliases } in
        cached := Some (file, scan);
        scan

let in_file file = List.map (fun (at, _, scan) -> (at, scan)) (scanned file).found
let whole file = (scanned file).whole

let known file description =
  let scan = scanned file in
  List.sort_uniq String.compare (labels_in scan.found description @ scan.more description)

let labels file at =
  let scan = scanned file in
  List.sort_uniq String.compare
    (List.concat_map
       (fun (binding, named, found) ->
         match Location.compare binding at with
         | 0 -> found.labels @ List.concat_map (fun (other, labels) -> match Location.compare other named with 0 -> labels | _ -> []) scan.reached.labels
         | _ -> [])
       scan.found)

let plain file =
  let scan = scanned file in
  scan.whole.traced @ scan.reached.plain

let kept file =
  let scan = scanned file in
  scan.whole.literals @ scan.reached.literals

let flagged file structure =
  let scan = scanned file in
  let rec mapper wrapped =
    object
      inherit Ast_traverse.map as super

      method! expression expression =
        Option.fold ~none:(super#expression expression)
          ~some:(fun (at, wrapper) ->
            let loc = expression.pexp_loc in
            let inner = (mapper (List.filter (fun (other, _) -> Location.compare other at <> 0) wrapped))#expression expression in
            match wrapper with
            | `Label Element -> [%expr React.unclonable [%e inner]]
            | `Label Optional -> [%expr Stdlib.Option.map React.unclonable [%e inner]]
            | `Argument -> [%expr React.unclonableArgument [%e inner]]
            | `Module -> [%expr React.unclonableModule (); [%e inner]])
          (List.find_opt (fun (at, _) -> Location.compare at expression.pexp_loc = 0) wrapped)

      method! value_binding binding =
        let binding = super#value_binding binding in
        match binding.pvb_pat.ppat_desc with
        | Ppat_var { loc; _ } ->
            let attributes =
              (match
                 ( List.exists (fun attribute -> String.equal attribute.attr_name.txt passes_name) binding.pvb_pat.ppat_attributes,
                   List.find_map (fun (at, fact) -> match Location.compare at loc with 0 -> Some fact | _ -> None) scan.helpers )
               with
              | false, Some fact -> [ passes_fact ~loc fact ]
              | true, (Some _ | None) | false, None -> [])
              @ List.filter_map
                  (fun (at, flows) -> match Location.compare at loc with 0 -> Some (Reach.fact ~loc flows) | _ -> None)
                  scan.reached.facts
              @ List.filter_map (fun (at, labels) -> match Location.compare at loc with 0 -> Some (fact ~loc labels) | _ -> None) scan.aliases
            in
            { binding with pvb_pat = { binding.pvb_pat with ppat_attributes = attributes @ binding.pvb_pat.ppat_attributes } }
        | _ -> binding
    end
  in
  (mapper
     (List.map (fun (at, given) -> (at, `Label given)) scan.whole.misses
     @ List.map (fun at -> (at, `Argument)) scan.reached.reported
     @ List.map (fun at -> (at, `Module)) scan.reached.packed))
    #structure structure
