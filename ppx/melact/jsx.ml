open Ppxlib
open Melhole_compiler
open Ast_builder.Default

(** The runtime that renders components of JavaScript React libraries. *)
type engine =
  | Compat  (** melact.compat: npm's React API on Melact's runtime. *)
  | Island  (** melact.island: npm's React itself, in islands. *)

let engine = ref Compat

let bridged engine name =
  Ldot (Ldot (Lident (match engine with Compat -> "Melact_compat" | Island -> "Melact_island"), "Bridge"), name)

let bridge ~loc engine name = pexp_ident ~loc { loc; txt = bridged engine name }

(** Where a [[@react.component]] value is declared: an interface file, whose implementation may rebind
    [make] (with [React.memo]), or a signature inside an implementation, whose [make] melact-ppx writes. *)
type declaring = Interface_file | Inline_signature

let declaring = ref Inline_signature

let foreign_components : (string list * string * engine) list ref = ref []

let foreign path name =
  match Longident.flatten_exn path with
  | written -> (
      match
        List.find_opt
          (fun (modules, bound, _) ->
            String.equal bound name
            &&
            let length = List.length written and full = List.length modules in
            length <= full && List.equal String.equal written (List.filteri (fun index _ -> index >= full - length) modules))
          !foreign_components
      with
      | Some (_, _, engine) -> `Foreign engine
      | None -> `Melact)
  | exception Invalid_argument _ -> `Melact

let keyed_hooks =
  [
    "useState"; "useReducer"; "useReducerWithMapState"; "useRef"; "useId"; "useEffect";
    "useLayoutEffect"; "useMemo"; "useCallback"; "useInsertionEffect"; "useSyncExternalStore"; "useSyncExternalStoreWithServer";
    "useDeferredValue";
  ]
  @ List.concat_map
      (fun base -> List.init 8 (fun arity -> base ^ string_of_int arity))
      [
        "useEffect"; "useLayoutEffect"; "useInsertionEffect"; "useMemo"; "useCallback";
        "useImperativeHandle";
      ]

let experimental_hooks = [ "useTransitionAsync"; "useOptimistic"; "useActionState" ]
let inline_fact = "melhole.inline"
let inline_version = 2
let hook_fact = "melhole.hook"
let hook_version = 4
let uncounted_hook = "melhole.hook_uncounted"

(** Whether melact-ppx tells, for each component and custom hook, what it compiled it to and why. *)
type explaining = Quiet | Explaining

let explaining = ref Quiet

let explained ~loc ~name text =
  match !explaining with
  | Quiet -> ()
  | Explaining -> Format.eprintf "%a@\nmelact: %s %s@." Location.print loc name text

(** Whether melact-ppx turns the [hook] alert back on in the branches, loops and callbacks of
    component bodies, or leaves it off in the whole file, for a project that calls hooks there
    knowingly. The file turns the alert off, so [-alert -hook] given to the compiler cannot. *)
type hook_order = Checked | Unchecked

let hook_order = ref Checked

(** The attribute of react-rules-of-hooks-ppx that opts one site out of the order check: melact-ppx
    leaves the alert off in the expression or [let] that carries it, and keeps the attribute. *)
let opts_out_of_hook_order attributes =
  List.exists (fun attribute -> String.equal attribute.attr_name.txt "disable_order_of_hooks") attributes

let with_hook_fact ~loc (fact : Graph.fact) pattern =
  {
    pattern with
    ppat_attributes =
      attribute ~loc ~name:{ loc; txt = hook_fact }
        ~payload:
          (PStr
             [
               pstr_eval ~loc
                 (pexp_tuple ~loc
                    [
                      eint ~loc hook_version;
                      eint ~loc fact.slots;
                      elist ~loc (List.map (estring ~loc) fact.through);
                      elist ~loc
                        (List.map
                           (fun argument ->
                             match argument with
                             | Graph.Position position -> pexp_variant ~loc "Position" (Some (eint ~loc position))
                             | Graph.Label label -> pexp_variant ~loc "Label" (Some (estring ~loc label)))
                           fact.later);
                      pexp_variant ~loc (match fact.page with Graph.Unread -> "Unread" | Graph.Read -> "Read") None;
                    ])
                 [];
             ])
      :: pattern.ppat_attributes;
  }

let environment = lazy (match Ocaml_common.Compmisc.initial_env () with environment -> Some environment | exception _ -> None)

(** A value of another file as its [.cmi] describes it, with the environment that names its types: known when the
    compiler gives the load path, as it does to a staged rewriter. *)
let imported path =
  match
    Option.bind (Ocaml_common.Longident.unflatten (Longident.flatten_exn path)) (fun lid ->
        Option.map
          (fun environment ->
            (environment, snd (Ocaml_common.Env.lookup_value ~use:false ~loc:Ocaml_common.Location.none lid environment)))
          (Lazy.force environment))
  with
  | exception _ -> None
  | found -> found

let imported_hook path =
  match imported path with
  | None -> None
  | Some (_, description) ->
      List.find_map
        (fun (attribute : Ocaml_common.Typedtree.attribute) ->
          match (attribute.attr_name.txt, attribute.attr_payload) with
          | name, PStr payload when String.equal name hook_fact -> (
              let rec items expression =
                match expression.pexp_desc with
                | Pexp_construct ({ txt = Lident "[]"; _ }, None) -> []
                | Pexp_construct ({ txt = Lident "::"; _ }, Some { pexp_desc = Pexp_tuple [ item; rest ]; _ }) -> item :: items rest
                | _ -> raise Exit
              in
              match Ppxlib_ast.Selected_ast.of_ocaml Structure payload with
              | [
               {
                 pstr_desc =
                   Pstr_eval
                     ( {
                         pexp_desc =
                           Pexp_tuple
                             [
                               { pexp_desc = Pexp_constant (Pconst_integer (version, None)); _ };
                               { pexp_desc = Pexp_constant (Pconst_integer (slots, None)); _ };
                               through;
                               later;
                               { pexp_desc = Pexp_variant ((("Unread" | "Read") as page), None); _ };
                             ];
                         _;
                       },
                       _ );
                 _;
               };
              ]
                when int_of_string version = hook_version ->
                  Some
                    (Graph.Counted
                    {
                      Graph.slots = int_of_string slots;
                      page = (match page with "Read" -> Graph.Read | _ -> Graph.Unread);
                      through =
                        List.map
                          (fun label ->
                            match label.pexp_desc with
                            | Pexp_constant (Pconst_string (label, _, _)) -> label
                            | _ -> raise Exit)
                          (items through);
                      later =
                        List.map
                          (fun argument ->
                            match argument.pexp_desc with
                            | Pexp_variant ("Position", Some { pexp_desc = Pexp_constant (Pconst_integer (position, None)); _ }) ->
                                Graph.Position (int_of_string position)
                            | Pexp_variant ("Label", Some { pexp_desc = Pexp_constant (Pconst_string (label, _, _)); _ }) ->
                                Graph.Label label
                            | _ -> raise Exit)
                          (items later);
                    })
              | _ -> None
              | exception _ -> None)
          | name, _ when String.equal name uncounted_hook -> Some Graph.Uncounted
          | _ -> None)
        description.val_attributes
let own_module = "Melhole_own_module__"

let without_component attributes =
  match
    List.partition
      (fun attribute -> String.equal attribute.attr_name.txt "react.component")
      attributes
  with
  | [], _ -> None
  | _ :: _, rest -> Some rest

let unwrap ~loc element =
  [%expr
    React.to_child [%e element]]

let react_text expression =
  let text name =
    match name with
    | "string" -> Some Element.String_text
    | "int" -> Some Int_text
    | "float" -> Some Float_text
    | _ -> None
  in
  match expression.pexp_desc with
  | Pexp_ident { txt = Ldot (Lident "React", "null"); _ } -> Some Element.Nothing
  | Pexp_apply
      ({ pexp_desc = Pexp_ident { txt = Ldot (Lident "React", name); _ }; _ }, [ (Nolabel, value) ])
  | Pexp_apply
      ( { pexp_desc = Pexp_ident { txt = Lident "|."; _ }; _ },
        [
          (Nolabel, value);
          (Nolabel, { pexp_desc = Pexp_ident { txt = Ldot (Lident "React", name); _ }; _ });
        ] ) ->
      Option.map (fun kind -> Element.Text (kind, value)) (text name)
  | _ -> None

let labelled_props ~loc labels =
  let fields =
    List.filter_map
      (fun label ->
        match label with
        | Nolabel | Labelled "ref" | Optional "ref" -> None
        | Labelled name -> Some (otag ~loc { loc; txt = name } [%type: unit])
        | Optional name -> Some (otag ~loc { loc; txt = name } [%type: unit option]))
      labels
  in
  [%type: [%t ptyp_object ~loc fields Closed] React.props]

let component ~loc ~name ~hooks ~summary ~order expression =
  let expression =
    let annotated =
      object
        inherit Ast_traverse.map as super

        method! value_binding binding =
          let binding = super#value_binding binding in
          let pattern typ =
            match binding.pvb_pat.ppat_desc with
            | Ppat_var _ -> binding.pvb_pat
            | _ -> { binding.pvb_pat with ppat_desc = Ppat_constraint (binding.pvb_pat, typ) }
          in
          match binding.pvb_constraint with
          | Some (Pvc_constraint { locally_abstract_univars = []; typ = { ptyp_desc = Ptyp_poly _; _ } }) | None -> binding
          | Some (Pvc_constraint { locally_abstract_univars = []; typ }) ->
              {
                binding with
                pvb_pat = pattern typ;
                pvb_expr = { binding.pvb_expr with pexp_desc = Pexp_constraint (binding.pvb_expr, typ) };
                pvb_constraint = None;
              }
          | Some (Pvc_coercion { ground; coercion }) ->
              {
                binding with
                pvb_pat = pattern coercion;
                pvb_expr = { binding.pvb_expr with pexp_desc = Pexp_coerce (binding.pvb_expr, ground, coercion) };
                pvb_constraint = None;
              }
          | Some (Pvc_constraint { locally_abstract_univars = _ :: _; _ }) -> binding
      end
    in
    annotated#expression expression
  in
  let rec gather forwarding expression =
    match expression.pexp_desc with
    | Pexp_apply
        ( {
            pexp_desc =
              Pexp_ident
                { txt = Ldot (Lident "React", ("memo" | "memoCustomCompareProps")); _ };
            _;
          },
          (Nolabel, inner) :: _ ) ->
        gather forwarding inner
    | Pexp_apply
        ( { pexp_desc = Pexp_ident { txt = Ldot (Lident "React", "forwardRef"); _ }; _ },
          [ (Nolabel, inner) ] ) ->
        gather `Forwards_ref inner
    | Pexp_function (params, None, Pfunction_body body) ->
        let more, body, forwarding = gather forwarding body in
        (params @ more, body, forwarding)
    | Pexp_function (params, Some (Pconstraint result), Pfunction_body body) ->
        (params, pexp_constraint ~loc:body.pexp_loc body result, forwarding)
    | Pexp_function (_, _, _) ->
        Location.raise_errorf ~loc:expression.pexp_loc
          "melact: a [@react.component] takes labelled arguments and returns an element"
    | _ -> ([], expression, forwarding)
  in
  let params, body =
    match gather `Plain expression with
    | params, body, `Plain -> (params, body)
    | params, body, `Forwards_ref -> (
        match List.rev params with
        | { pparam_desc = Pparam_val (Nolabel, None, reference); _ } :: labelled ->
            ( List.rev labelled
              @ [
                  {
                    pparam_loc = loc;
                    pparam_desc =
                      Pparam_val (Optional "ref", None, [%pat? __melhole_forwarded_ref]);
                  };
                ],
              [%expr
                let [%p reference] = ReactDOM.Ref.forwarded __melhole_forwarded_ref in
                [%e body]] )
        | _ ->
            Location.raise_errorf ~loc
              "melact: React.forwardRef takes a function whose last argument is the ref")
  in
  let rec trailing params =
    match params with
    | [] -> `Missing
    | [ { pparam_desc = Pparam_val (Nolabel, None, _); _ } ] -> `Present
    | { pparam_desc = Pparam_val (Nolabel, _, _); pparam_loc; _ } :: _ ->
        Location.raise_errorf ~loc:pparam_loc
          "melact: only the last argument of a [@react.component] may be unlabelled"
    | _ :: rest -> trailing rest
  in
  let names =
    List.mapi
      (fun index _ -> Printf.sprintf "__melhole_prop_%d" index)
      (List.filter
         (fun param ->
           match param.pparam_desc with
           | Pparam_val ((Labelled _ | Optional _), _, _) -> true
           | Pparam_val (Nolabel, _, _) | Pparam_newtype _ -> false)
         params)
  in
  let next = ref names in
  let defaulted = ref [] in
  let aliased =
    List.map
      (fun param ->
        match (param.pparam_desc, !next) with
        | Pparam_val (((Labelled _ | Optional _) as label), default, pattern), name :: rest
          -> (
            next := rest;
            let named =
              match pattern.ppat_desc with
              | Ppat_constraint (inner, type_) ->
                  { pattern with ppat_desc = Ppat_constraint (ppat_alias ~loc inner { loc; txt = name }, type_) }
              | _ -> ppat_alias ~loc pattern { loc; txt = name }
            in
            match (label, default) with
            | Optional _, Some default ->
                let given = name ^ "_given" in
                defaulted := (named, given, default) :: !defaulted;
                { param with pparam_desc = Pparam_val (label, None, pvar ~loc given) }
            | (Labelled _ | Optional _ | Nolabel), _ -> { param with pparam_desc = Pparam_val (label, default, named) })
        | Pparam_val ((Labelled _ | Optional _), _, _), []
        | Pparam_val (Nolabel, _, _), _
        | Pparam_newtype _, _ ->
            param)
      params
  in
  let complete =
    match trailing params with
    | `Present -> aliased
    | `Missing ->
        aliased @ [ { pparam_loc = loc; pparam_desc = Pparam_val (Nolabel, None, [%pat? ()]) } ]
  in
  let rendering = Graph.rendering ~hooks:summary expression in
  (match rendering with
  | Graph.Pure -> explained ~loc ~name "is Component.pure: its render reads only props, state, context and hooks"
  | Graph.Reads_the_page { loc; reason } ->
      explained ~loc ~name ("is Component.make, scheduled with the components that read the page: " ^ reason)
  | Graph.Impure { loc; reason } -> explained ~loc ~name ("is Component.make and renders whole on every update: " ^ reason));
  let definition =
    lazy
      (Hoist.hoist ~loc ~unused:Hoist.Kept "component"
         (match rendering with
         | Graph.Pure -> [%expr Melact_runtime.Component.pure ~name:[%e estring ~loc name]]
         | Graph.Reads_the_page _ | Graph.Impure _ -> [%expr Melact_runtime.Component.make ~name:[%e estring ~loc name]]))
  in
  let read_fields =
    List.concat_map
      (fun param ->
        match param.pparam_desc with
        | Pparam_val ((Labelled _ | Optional _), None, { ppat_desc = Ppat_var { txt; _ } | Ppat_constraint ({ ppat_desc = Ppat_var { txt; _ }; _ }, _); _ })
          ->
            [ (txt, Free.use txt body) ]
        | Pparam_val _ | Pparam_newtype _ -> [])
      params
  in
  let field_inputs =
    let labelled =
      List.filter_map
        (fun param ->
          match param.pparam_desc with
          | Pparam_val ((Labelled _ | Optional _), default, pattern) -> Some (default, pattern)
          | Pparam_val (Nolabel, _, _) | Pparam_newtype _ -> None)
        params
    in
    List.map2
      (fun name (default, pattern) ->
        let variable =
          match pattern.ppat_desc with
          | Ppat_var { txt; _ } | Ppat_constraint ({ ppat_desc = Ppat_var { txt; _ }; _ }, _) -> Some txt
          | _ -> None
        in
        match (default, Option.bind variable (fun variable -> List.assoc_opt variable read_fields)) with
        | None, Some (Free.Fields fields) ->
            List.rev_map (fun field -> [%expr Melhole.View.Input [%e pexp_field ~loc (evar ~loc name) field]]) fields
        | (None | Some _), (Some (Free.Fields _ | Whole) | None) -> [ [%expr Melhole.View.Input [%e evar ~loc name]] ])
      names
      (List.filteri (fun index _ -> index < List.length names) labelled)
  in
  let inputs = pexp_array ~loc (List.concat field_inputs) in
  let props =
    let rec bits offset patterns counts =
      match (patterns, counts) with
      | pattern :: patterns, count :: counts ->
          let mask = match offset + count <= 30 with true -> ((1 lsl count) - 1) lsl offset | false -> Graph.every_source in
          List.map (fun name -> (name, mask)) (Free.bound pattern) @ bits (offset + count) patterns counts
      | [], _ | _, [] -> []
    in
    bits 0
      (List.filter_map
         (fun param ->
           match param.pparam_desc with
           | Pparam_val ((Labelled _ | Optional _), _, pattern) -> Some pattern
           | Pparam_val (Nolabel, _, _) | Pparam_newtype _ -> None)
         params)
      (List.map List.length field_inputs)
  in
  let stateful expression =
    let finder =
      object
        inherit [[ `Pure | `Stateful ]] Ast_traverse.fold as super

        method! expression expression found =
          match (found, expression.pexp_desc) with
          | `Stateful, _ -> `Stateful
          | `Pure, Pexp_ident { txt; _ } -> (
              match Melhole_compiler.Hook_name.of_name (Longident.last_exn txt) with
              | Hook _ -> `Stateful
              | Plain -> `Pure)
          | `Pure, Pexp_apply (callee, _) -> (
              match summary callee with Some _ -> `Stateful | None -> super#expression expression found)
          | `Pure, _ -> super#expression expression found
      end
    in
    finder#expression expression `Pure
  in
  let kind = stateful body in
  let body =
    match (kind, !Element.output) with
    | `Pure, _ | `Stateful, Element.Server -> body
    | `Stateful, (Element.Client_only | Element.Hydratable) -> (
        let sites = ref 0 in
        let untagged =
          object
            inherit Ast_traverse.map as super

            method! expression expression =
              let expression = super#expression expression in
              match expression.pexp_desc with
              | Pexp_apply (({ pexp_desc = Pexp_ident { txt = Lident _; loc }; _ } as callee), arguments)
                when Option.is_some (Element.without_jsx expression.pexp_attributes) ->
                  {
                    expression with
                    pexp_desc = Pexp_apply ({ callee with pexp_desc = Pexp_ident { txt = Ldot (Lident "Tag", "tag"); loc } }, arguments);
                  }
              | _ -> expression
          end
        in
        let bound_here =
          let collector =
            object
              inherit [string list] Ast_traverse.fold as super

              method! pattern pattern found =
                super#pattern pattern
                  (match pattern.ppat_desc with
                  | Ppat_var { txt; _ } | Ppat_alias (_, { txt; _ }) -> txt :: found
                  | _ -> found)
            end
          in
          List.fold_left
            (fun found param ->
              match param.pparam_desc with Pparam_val (_, _, pattern) -> collector#pattern pattern found | Pparam_newtype _ -> found)
            (collector#expression body []) params
        in
        let asked = ref 0 in
        let primitive value cell =
          let operation txt =
            match List.filter (fun part -> not (String.equal part "Stdlib")) (Longident.flatten_exn txt) with
            | [
                ( "+" | "-" | "*" | "/" | "mod" | "+." | "-." | "*." | "/." | "~-" | "~-." | "==" | "!=" | "&&" | "||" | "not"
                | "^" | "abs" | "abs_float" | "succ" | "pred" | "float_of_int" | "int_of_float" | "string_of_int" | "fst"
                | "snd" );
              ]
            | [ ("Array" | "String"); ("length" | "get" | "unsafe_get") ]
            | [ "Js"; ("Array" | "Array2" | "String" | "String2"); "length" ] ->
                `Constant_time
            | [ ("=" | "<>" | "<" | ">" | "<=" | ">=" | "compare" | "min" | "max") ] -> `Compared
            | _ -> `Costly
            | exception Invalid_argument _ -> `Costly
          in
          let rec cheap value =
            let all values =
              List.fold_left (fun found value -> match found with `Cheap -> cheap value | `Costly -> `Costly) `Cheap values
            in
            match value.pexp_desc with
            | Pexp_ident _ | Pexp_constant _ | Pexp_construct (_, None) | Pexp_variant (_, None) -> `Cheap
            | Pexp_field (inner, _) | Pexp_constraint (inner, _) -> cheap inner
            | Pexp_ifthenelse (test, yes, Some no) -> all [ test; yes; no ]
            | Pexp_match (target, cases) ->
                all (target :: List.concat_map (fun case -> Option.to_list case.pc_guard @ [ case.pc_rhs ]) cases)
            | Pexp_apply ({ pexp_desc = Pexp_ident { txt; _ }; _ }, arguments) -> (
                match operation txt with
                | `Constant_time | `Compared -> all (List.map snd arguments)
                | `Costly -> `Costly)
            | _ -> `Costly
          in
          match cheap value with
          | `Costly -> cell value
          | `Cheap ->
              let compared = ref [] in
              let marker =
                object
                  inherit Ast_traverse.map as super

                  method! expression expression =
                    let expression = super#expression expression in
                    match expression.pexp_desc with
                    | Pexp_apply (({ pexp_desc = Pexp_ident { txt; _ }; _ } as callee), arguments) -> (
                        match operation txt with
                        | `Compared ->
                            let arguments =
                              List.map
                                (fun (label, argument) ->
                                  let question, argument = Melhole_typed.Question.expression argument in
                                  compared := question :: !compared;
                                  (label, argument))
                                arguments
                            in
                            { expression with pexp_desc = Pexp_apply (callee, arguments) }
                        | `Constant_time | `Costly -> expression)
                    | _ -> expression
                end
              in
              let question, value = Melhole_typed.Question.expression (marker#expression value) in
              incr asked;
              Melhole_typed.Site.expression (cell value) ~decide:(fun file cell ->
                  let not_immediate =
                    List.find_opt
                      (fun question ->
                        match Option.map Melhole_typed.Mutability.of_answer (Melhole_typed.File.answer file question) with
                        | Some Melhole_typed.Mutability.Immediate -> false
                        | Some (Melhole_typed.Mutability.Immutable_boxed | Mutable_inside | Unknown) | None -> true)
                      (question :: !compared)
                  in
                  match (not_immediate, cell.pexp_desc) with
                  | ( None,
                      Pexp_let
                        ( _,
                          _,
                          {
                            pexp_desc =
                              Pexp_match (_, [ _; { pc_rhs = { pexp_desc = Pexp_apply (_, [ _; _; _; (Nolabel, stored) ]); _ }; _ } ]);
                            _;
                          } ) ) ->
                      stored
                  | _ -> cell)
        in
        let cache value =
          match (stateful value, Free.captured (untagged#expression value)) with
          | `Stateful, _ | `Pure, Volatile -> value
          | `Pure, Reads names -> (
              let captures =
                List.map (evar ~loc)
                  (List.filter (fun name -> List.mem name bound_here) names)
              in
              let at = !sites and count = List.length captures in
              sites := at + count + 1;
              let lookup =
                match captures with
                | [] -> [%expr Melact_runtime.Memo.lookup0 __melact_memo [%e eint ~loc at]]
                | [ a ] -> [%expr Melact_runtime.Memo.lookup1 __melact_memo [%e eint ~loc at] [%e a]]
                | [ a; b ] -> [%expr Melact_runtime.Memo.lookup2 __melact_memo [%e eint ~loc at] [%e a] [%e b]]
                | [ a; b; c ] ->
                    [%expr Melact_runtime.Memo.lookup3 __melact_memo [%e eint ~loc at] [%e a] [%e b] [%e c]]
                | [ a; b; c; d ] ->
                    [%expr Melact_runtime.Memo.lookup4 __melact_memo [%e eint ~loc at] [%e a] [%e b] [%e c] [%e d]]
                | more ->
                    [%expr
                      Melact_runtime.Memo.lookup __melact_memo [%e eint ~loc at]
                        [%e pexp_array ~loc (List.map (fun capture -> [%expr Melhole.View.Input [%e capture]]) more)]]
              in
              primitive value (fun value ->
                  [%expr
                    let __melact_found = [%e lookup] in
                    match Melact_runtime.Memo.kept __melact_found with
                    | Some __melact_kept -> __melact_kept
                    | None -> Melact_runtime.Memo.store __melact_memo [%e eint ~loc (at + count)] __melact_found [%e value]]))
        in
        let rec worth value =
          match value.pexp_desc with
          | Pexp_function _ | Pexp_record _ | Pexp_array _ | Pexp_tuple _ | Pexp_construct (_, Some _)
          | Pexp_variant (_, Some _) ->
              `Worth
          | Pexp_apply _ when Option.is_some (Element.without_jsx value.pexp_attributes) -> `Worth
          | Pexp_apply
              ( {
                  pexp_desc =
                    Pexp_ident
                      { txt = Ldot (Ldot (Lident "ReactDOM", "Style"), ("make" | "combine" | "unsafeAddProp")); _ };
                  _;
                },
                _ ) ->
              `Worth
          | Pexp_constraint (inner, _) -> worth inner
          | _ -> `Not
        in
        let walker =
          object (walker)
            inherit Ast_traverse.map as super

            method! expression expression =
              let passed value =
                let inner = match value.pexp_desc with Pexp_function _ -> value | _ -> walker#expression value in
                match worth value with `Worth -> cache inner | `Not -> inner
              in
              match expression.pexp_desc with
              | Pexp_function _ -> expression
              | Pexp_let (Nonrecursive, bindings, rest) ->
                  let bound binding =
                    let named =
                      match binding.pvb_pat.ppat_desc with
                      | Ppat_var { txt; _ } | Ppat_constraint ({ ppat_desc = Ppat_var { txt; _ }; _ }, _) -> Some txt
                      | _ -> None
                    in
                    let value = binding.pvb_expr in
                    let kept =
                      Option.bind (match binding.pvb_constraint with Some _ -> None | None -> named) (fun name ->
                          match value.pexp_desc with
                          | Pexp_function _ -> Some (Polymorphic.kept binding.pvb_pat value rest)
                          | Pexp_ident _ | Pexp_constant _ | Pexp_construct (_, None) | Pexp_variant (_, None) -> None
                          | _ -> (
                              match Frozen.uses name rest with
                              | Frozen.Read_only -> Some (walker#expression value)
                              | Frozen.Possibly_changed -> None))
                    in
                    Option.fold
                      ~none:{ binding with pvb_expr = (match value.pexp_desc with Pexp_function _ -> value | _ -> walker#expression value) }
                      ~some:(fun inner ->
                        let cached = cache inner in
                        {
                          binding with
                          pvb_expr =
                            (match cached == inner with
                            | true -> cached
                            | false ->
                                {
                                  cached with
                                  pexp_attributes =
                                    attribute ~loc ~name:{ txt = "melhole.cached"; loc }
                                      ~payload:(PStr [ pstr_eval ~loc inner [] ])
                                    :: cached.pexp_attributes;
                                });
                        })
                      kept
                  in
                  { expression with pexp_desc = Pexp_let (Nonrecursive, List.map bound bindings, walker#expression rest) }
              | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (path, name); _ }; _ }, _)
                when Option.is_some (Element.without_jsx expression.pexp_attributes)
                     && foreign path (match name with "createElement" -> "make" | other -> other) <> `Melact ->
                  expression
              | Pexp_apply (({ pexp_desc = Pexp_ident { txt = Ldot _; _ }; _ } as callee), arguments)
                when Option.is_some (Element.without_jsx expression.pexp_attributes) ->
                  {
                    expression with
                    pexp_desc =
                      Pexp_apply
                        ( callee,
                          List.map
                            (fun (label, value) ->
                              match (label, Element.list_items value) with
                              | (Labelled "key" | Nolabel), _ -> (label, value)
                              | Labelled "children", Some items ->
                                  (label, { value with pexp_desc = (elist ~loc (List.map passed items)).pexp_desc })
                              | (Labelled _ | Optional _), _ -> (label, passed value))
                            arguments );
                  }
              | _ -> super#expression expression
          end
        in
        let remembered walked count =
          let made =
            [%expr
              let __melact_memo =
                Melact_runtime.Memo.cells
                  [%e Hoist.hoist ~loc ~unused:Hoist.Kept "hook" [%expr (Melact_runtime.Hook.key () : Melact_runtime.Memo.t Melact_runtime.Hook.key)]]
                  [%e eint ~loc count]
              in
              [%e walked]]
          in
          let placed expression =
            match expression.pexp_desc with
            | Pexp_apply
                ( ({ pexp_desc = Pexp_ident { txt = Ldot (Ldot (Lident "Melact_runtime", "Memo"), name); _ }; _ } as callee),
                  (Nolabel, ({ pexp_desc = Pexp_ident { txt = Lident "__melact_memo"; _ }; _ } as cells))
                  :: (Nolabel, { pexp_desc = Pexp_constant (Pconst_integer (digits, None)); pexp_loc; _ })
                  :: rest ) ->
                Option.map
                  (fun taken ->
                    ( int_of_string digits,
                      taken,
                      fun at -> { expression with pexp_desc = Pexp_apply (callee, (Nolabel, cells) :: (Nolabel, eint ~loc:pexp_loc at) :: rest) } ))
                  (match (name, rest) with
                  | ("lookup0" | "lookup1" | "graph" | "store"), _ -> Some 1
                  | "lookup2", _ -> Some 2
                  | "lookup3", _ -> Some 3
                  | "lookup4", _ -> Some 4
                  | "lookup", (Nolabel, { pexp_desc = Pexp_array captured; _ }) :: _ -> Some (List.length captured)
                  | _ -> None)
            | _ -> None
          in
          match !asked with
          | 0 -> made
          | _ ->
              Melhole_typed.Site.expression made ~decide:(fun _ made ->
                  match made.pexp_desc with
                  | Pexp_let (flag, [ ({ pvb_expr = { pexp_desc = Pexp_apply (cells, [ key; _ ]); _ } as counted; _ } as binding) ], walked) ->
                      let used =
                        let finder =
                          object
                            inherit [int list] Ast_traverse.fold as super

                            method! expression expression found =
                              super#expression expression
                                (Option.fold ~none:found
                                   ~some:(fun (at, taken, _) -> List.init taken (fun index -> at + index) @ found)
                                   (placed expression))
                          end
                        in
                        List.sort_uniq Int.compare (finder#expression walked [])
                      in
                      let renumbered =
                        object
                          inherit Ast_traverse.map as super

                          method! expression expression =
                            let expression = super#expression expression in
                            Option.fold ~none:expression
                              ~some:(fun (at, _, moved) -> Option.fold ~none:expression ~some:moved (List.find_index (Int.equal at) used))
                              (placed expression)
                        end
                      in
                      {
                        made with
                        pexp_desc =
                          Pexp_let
                            ( flag,
                              [
                                {
                                  binding with
                                  pvb_expr =
                                    { counted with pexp_desc = Pexp_apply (cells, [ key; (Nolabel, eint ~loc (max 1 (List.length used))) ]) };
                                };
                              ],
                              renumbered#expression walked );
                      }
                  | _ -> made)
        in
        match
          match rendering with
          | Graph.Pure -> Graph.plan ~hooks ~inputs:(List.length (List.concat field_inputs)) ~props ~volatile:Graph.Renders_whole body
          | Graph.Reads_the_page _ ->
              Graph.plan ~hooks ~inputs:(List.length (List.concat field_inputs)) ~props ~volatile:Graph.Runs_every_render body
          | Graph.Impure why -> Error why
        with
        | Ok plan ->
            explained ~loc ~name
              (Printf.sprintf "has an update graph of %d step%s: a change runs only the steps it reaches"
                 (List.length plan.steps)
                 (match plan.steps with [ _ ] -> "" | [] | _ :: _ :: _ -> "s"));
            let held pattern mask ~source ~step value kept rest =
              let at = !sites in
              sites := at + 1;
              let cell value =
                [%expr
                  let __melact_found =
                    Melact_runtime.Memo.graph __melact_memo [%e eint ~loc at] __melact_changed [%e eint ~loc mask]
                  in
                  match Melact_runtime.Memo.kept __melact_found with
                  | Some __melact_kept -> [%e kept]
                  | None -> Melact_runtime.Memo.store __melact_memo [%e eint ~loc at] __melact_found [%e value]]
              in
              let found = match step with `Hook -> cell value | `Derived -> primitive value cell in
              [%expr
                let [%p pattern] =
                  [%e
                    {
                      found with
                      pexp_attributes =
                        attribute ~loc ~name:{ txt = "melhole.cached"; loc } ~payload:(PStr [ pstr_eval ~loc source [] ])
                        :: found.pexp_attributes;
                    }]
                in
                [%e rest]]
            in
            let graphed =
              List.fold_right
                (fun step rest ->
                  match step with
                  | Graph.Statement value -> [%expr [%e walker#expression value]; [%e rest]]
                  | Graph.Called (pattern, value) -> [%expr let [%p pattern] = [%e value] in [%e rest]]
                  | Graph.Context { pattern; context; bit } ->
                      held pattern bit ~source:[%expr React.useContext [%e context]] ~step:`Hook
                        [%expr
                          Melact_runtime.Instance.consume_source (Melact_runtime.Instance.current ())
                            (Melact_runtime.Instance.Bits [%e eint ~loc bit])
                            (match [%e context] with React.Context.Context __melact_context -> __melact_context)]
                        [%expr __melact_kept] rest
                  | Graph.Memo { pattern; hook; mask } ->
                      held pattern mask ~source:hook ~step:`Hook [%expr ([%e hook] [@alert "-hook"])]
                        [%expr Melact_runtime.Instance.skip_hook (); __melact_kept] rest
                  | Graph.Effect { hook; mask } ->
                      [%expr
                        (match Melact_runtime.Instance.reaches __melact_changed [%e eint ~loc mask] with
                        | Melact_runtime.Instance.Unreached -> Melact_runtime.Instance.skip_hook ()
                        | Melact_runtime.Instance.Reached -> (([%e hook] [@alert "-hook"]) : unit));
                        [%e rest]]
                  | Graph.Derived { pattern; value; mask } ->
                      held pattern mask ~source:value ~step:`Derived (walker#expression value) [%expr __melact_kept] rest
                  | Graph.Bound binding -> pexp_let ~loc Nonrecursive [ binding ] rest)
                plan.steps
                [%expr
                  match Melact_runtime.Instance.reaches __melact_changed [%e eint ~loc plan.reads] with
                  | Melact_runtime.Instance.Unreached -> React.of_child Melact_runtime.Instance.unchanged
                  | Melact_runtime.Instance.Reached -> [%e walker#expression plan.result]]
            in
            remembered [%expr let __melact_changed = Melact_runtime.Instance.changed () in [%e graphed]] (max 1 !sites)
        | Error { loc = at; reason } -> (
            (match rendering with
            | Graph.Impure _ -> ()
            | Graph.Pure | Graph.Reads_the_page _ ->
                explained ~loc:at ~name ("has no update graph, so every step of its render runs on every update: " ^ reason));
            let walked = walker#expression body in
            match !sites with 0 -> body | count -> remembered walked count))
  in
  let checked =
    let alerted change expression =
      {
        expression with
        pexp_attributes =
          attribute ~loc:expression.pexp_loc ~name:{ txt = "alert"; loc = expression.pexp_loc }
            ~payload:(PStr [ pstr_eval ~loc (estring ~loc change) [] ])
          :: expression.pexp_attributes;
      }
    in
    let marker =
      object (self)
        inherit Ast_traverse.map as super

        method! value_binding binding =
          match (opts_out_of_hook_order binding.pvb_attributes, binding.pvb_pat.ppat_desc) with
          | true, _ -> { binding with pvb_expr = alerted "-hook" binding.pvb_expr }
          | false, (Ppat_var { txt; _ } | Ppat_constraint ({ ppat_desc = Ppat_var { txt; _ }; _ }, _)) -> (
              (* A custom hook of the body calls hooks at its own top level, in its branches, loops and callbacks not. *)
              let rec hooked expression =
                match (opts_out_of_hook_order expression.pexp_attributes, expression.pexp_desc) with
                | true, _ -> alerted "-hook" expression
                | false, Pexp_newtype (name, inner) -> { expression with pexp_desc = Pexp_newtype (name, hooked inner) }
                | false, Pexp_constraint (inner, typ) -> { expression with pexp_desc = Pexp_constraint (hooked inner, typ) }
                | false, Pexp_function (params, constraint_, Pfunction_body body) ->
                    { expression with pexp_desc = Pexp_function (List.map self#function_param params, constraint_, Pfunction_body (hooked body)) }
                | false, _ -> self#expression expression
              in
              match Melhole_compiler.Hook_name.of_name txt with
              | Hook _ -> { binding with pvb_expr = hooked binding.pvb_expr }
              | Plain -> super#value_binding binding)
          | false, _ -> super#value_binding binding

        method! expression expression =
          match (opts_out_of_hook_order expression.pexp_attributes, super#expression expression) with
          | true, _ -> alerted "-hook" expression
          | false, ({ pexp_desc = Pexp_ifthenelse (test, yes, no); _ } as marked) ->
              { marked with pexp_desc = Pexp_ifthenelse (test, alerted "+hook" yes, Option.map (alerted "+hook") no) }
          | false, ({ pexp_desc = Pexp_match (target, cases); _ } as marked) ->
              {
                marked with
                pexp_desc =
                  Pexp_match (target, List.map (fun case -> { case with pc_rhs = alerted "+hook" case.pc_rhs }) cases);
              }
          | false, ({ pexp_desc = Pexp_function _; _ } as marked) -> alerted "+hook" marked
          | false, ({ pexp_desc = Pexp_while (test, body); _ } as marked) ->
              { marked with pexp_desc = Pexp_while (test, alerted "+hook" body) }
          | false, ({ pexp_desc = Pexp_for (pattern, low, high, direction, body); _ } as marked) ->
              { marked with pexp_desc = Pexp_for (pattern, low, high, direction, alerted "+hook" body) }
          | false, marked -> marked
      end
    in
    match order with Checked -> marker#expression body | Unchecked -> body
  in
  let keyed =
    match List.rev complete with
    | last :: labelled ->
        List.rev labelled
        @ [
            {
              pparam_loc = loc;
              pparam_desc =
                Pparam_val
                  ( Optional "key",
                    None,
                    match !Element.output with
                    | Element.Server -> [%pat? (_ : string option)]
                    | Element.Client_only | Element.Hydratable -> [%pat? __melhole_key] );
            };
            last;
          ]
    | [] -> complete
  in
  let element =
    match (kind, !Element.output) with
    | `Stateful, Element.Server ->
        [%expr React.of_child (Melact_server.Component.render (fun () -> [%e unwrap ~loc checked]))]
    | `Pure, Element.Server ->
        [%expr
          React.of_child
            (Melhole_server.element (fun __melhole_writer ->
                 Melhole_server.write __melhole_writer [%e unwrap ~loc body]))]
    | `Stateful, (Element.Client_only | Element.Hydratable) ->
        [%expr
          React.of_child
            (Melact_runtime.Instance.component [%e Lazy.force definition] [%e inputs] (fun () -> [%e unwrap ~loc checked]))]
    | `Pure, (Element.Client_only | Element.Hydratable) ->
        [%expr React.of_child (Melhole.View.pure [%e Lazy.force definition] [%e inputs] (fun () -> [%e unwrap ~loc body]))]
  in
  let with_defaults body =
    List.fold_left
      (fun body (named, given, default) ->
        match !Element.output with
        | Element.Server ->
            [%expr
              let [%p named] = match [%e evar ~loc given] with Some __melhole_value -> __melhole_value | None -> [%e default] in
              [%e body]]
        | Element.Client_only | Element.Hydratable ->
            [%expr
              let [%p named] =
                match [%e evar ~loc given] with
                | Some __melhole_value when not (Js.Undefined.testAny __melhole_value) -> __melhole_value
                | Some _ | None -> [%e default]
              in
              [%e body]])
      body !defaulted
  in
  let labels =
    List.filter_map
      (fun param ->
        match param.pparam_desc with
        | Pparam_val ((Labelled "ref" | Optional "ref" | Nolabel), _, _) | Pparam_newtype _ -> None
        | Pparam_val (((Labelled _ | Optional _) as label), _, _) -> Some label)
      params
  in
  let props = labelled_props ~loc labels in
  let constructed =
    pexp_construct ~loc { loc; txt = Ldot (Lident "React", "Props") }
      (Some
         (match !Element.output with
         | Element.Server -> [%expr __melhole_element]
         | Element.Client_only | Element.Hydratable ->
             [%expr
               match __melhole_key with
               | None -> __melhole_element
               | Some key -> React.of_child (Melhole.View.with_key key (React.to_child __melhole_element))]))
  in
  ( labels,
    props,
    [%expr
      ([%e
         pexp_function ~loc keyed None
           (Pfunction_body
              (with_defaults [%expr
                let __melhole_element = [%e element] in
                [%e pexp_constraint ~loc constructed props]]))]
      [@warning "-16"])] )

let props_name name = match name with "make" -> "makeProps" | other -> other ^ "Props"

let from_object ~loc builder labels =
  pexp_apply ~loc builder
    (List.filter_map
       (fun label ->
         match label with
         | Optional "key" -> Some (label, [%expr None])
         | Labelled name | Optional name ->
             Some (label, pexp_send ~loc [%expr Js.OO.unsafe_downgrade __melact_object] { loc; txt = name })
         | Nolabel -> None)
       labels
    @ [ (Nolabel, [%expr ()]) ])

(** Marks a component React's [createElement], [jsx] or [memo] takes, which stays as it is. *)
let taken = "melact.taken"

(** Marks a component written as JSX that a clone builds again, whose labels read [__melact_overrides]. *)
let overridden = "melact.overridden"

(** Modules whose [use…] functions are React's hooks, from [-hook-modules]. *)
let hook_modules = ref []

(** Whether [open React] is in force, so that a bare [useState] is React's. *)
type opened = Opened | Closed

let rec with_unit typ =
  match typ.ptyp_desc with
  | Ptyp_arrow (((Labelled _ | Optional _) as label), argument, result) ->
      { typ with ptyp_desc = Ptyp_arrow (label, argument, with_unit result) }
  | Ptyp_arrow (Nolabel, _, _) -> typ
  | _ ->
      let loc = typ.ptyp_loc in
      [%type: unit -> [%t typ]]

let foreign_name name = name ^ "__foreign"

let mapper =
  object (self)
    inherit Hooked_scope.mapper as super

    method private frontend =
      {
        Element.name = "melact";
        locals = self#locals;
        definitions = self#definitions;
        map = self#expression;
        wrap = (fun loc child -> [%expr React.of_child [%e child]]);
        unwrap = (fun loc element -> unwrap ~loc element);
        handlers = Element.Closures;
        throwing = Element.Recovers;
        handler =
          (fun loc { requirement; value; _ } ->
            let native = [%expr React.Event.ofNative __melhole_event] in
            match requirement with
            | `Required ->
                [%expr (fun __melhole_event -> [%e value] [%e native])]
            | `Optional ->
                [%expr
                  
                    (fun __melhole_event -> Stdlib.Option.iter (fun handle -> handle [%e native]) [%e value])]);
        style =
          (fun loc requirement value ->
            match requirement with
            | `Required -> [%expr (ReactDOM.Style.declarations [%e value])]
            | `Optional ->
                [%expr
                  
                    (Stdlib.Option.fold ~none:[] ~some:ReactDOM.Style.declarations [%e value])]);
        reference =
          (fun loc requirement value ->
            match requirement with
            | `Required -> [%expr (ReactDOM.Ref.identity [%e value], ReactDOM.Ref.attach [%e value])]
            | `Optional ->
                [%expr
                  ( Stdlib.Option.fold ~none:ReactDOM.Ref.absent ~some:ReactDOM.Ref.identity [%e value],
                    Stdlib.Option.fold ~none:ignore ~some:ReactDOM.Ref.attach [%e value] )]);
        inner_html =
          (fun loc value ->
            match !Element.output with
            | Element.Server -> [%expr ReactDOM.html_of [%e value]]
            | Element.Client_only | Element.Hydratable -> [%expr Melhole.View.html_of [%e value]]);
        ids = Element.Tree_ids;
        classify = react_text;
        extra = (fun _ -> None);
        gates = (fun _ -> Element.Ungated);
        each =
          (fun loc item ->
            let rec piped expression =
              match expression.pexp_desc with
              | Pexp_apply
                  ( { pexp_desc = Pexp_ident { txt = Lident (("|." | "|>") as pipe); _ }; _ },
                    [ (Nolabel, subject); (Nolabel, step) ] ) ->
                  let subject = piped subject in
                  let applied =
                    match (pipe, step.pexp_desc) with
                    | "|.", Pexp_apply (callee, arguments) -> Pexp_apply (callee, (Nolabel, subject) :: arguments)
                    | _, Pexp_apply (callee, arguments) -> Pexp_apply (callee, arguments @ [ (Nolabel, subject) ])
                    | _, _ -> Pexp_apply (step, [ (Nolabel, subject) ])
                  in
                  { expression with pexp_desc = applied }
              | Pexp_apply
                  ( {
                      pexp_desc =
                        Pexp_apply
                          ( { pexp_desc = Pexp_ident { txt = Lident "|."; _ }; _ },
                            [ (Nolabel, subject); (Nolabel, step) ] );
                      _;
                    },
                    arguments ) ->
                  { expression with pexp_desc = Pexp_apply (step, (Nolabel, piped subject) :: arguments) }
              | _ -> expression
            in
            let mapping =
              match (piped item).pexp_desc with
              | Pexp_apply
                  ( { pexp_desc = Pexp_ident { txt = Ldot (Lident "React", (("array" | "list") as shown)); _ }; _ },
                    [ (Nolabel, inner) ] ) -> (
                  let rec flattened expression =
                    match expression.pexp_desc with
                    | Pexp_apply ({ pexp_desc = Pexp_apply (callee, first); _ }, rest) ->
                        flattened { expression with pexp_desc = Pexp_apply (callee, first @ rest) }
                    | _ -> expression
                  in
                  match (flattened (piped inner)).pexp_desc with
                  | Pexp_apply (({ pexp_desc = Pexp_ident { txt; _ }; _ } as callee), arguments) -> (
                      let path = match Longident.flatten_exn txt with path -> path | exception Invalid_argument _ -> [] in
                      let unlabelled = List.filter_map (fun (label, value) -> match label with Nolabel -> Some value | Labelled _ | Optional _ -> None) arguments in
                      let shape expression =
                        match expression.pexp_desc with
                        | Pexp_function _ -> `Function
                        | Pexp_ident { txt = Lident name; _ } -> (
                            match Option.map (fun definition -> definition.pexp_desc) (List.assoc_opt name self#definitions) with
                            | Some (Pexp_function _) -> `Function
                            | Some _ | None -> `Opaque)
                        | _ -> `Opaque
                      in
                      let given =
                        match (path, arguments, unlabelled) with
                        | (["Stdlib"; "Array"; ("map" | "mapi")] | ["Stdlib"; "List"; "map"]), [ _; _ ], [ row; items ]
                          ->
                            Some (path, row, items)
                        | ["Belt"; "Array"; "map"], [ _; _ ], [ items; row ]
                          ->
                            Some (path, row, items)
                        | (["Array"; ("map" | "mapi")] | ["List"; "map"]), [ _; _ ], [ first; second ] -> (
                            match (path, shape first, shape second) with
                            | _, `Function, `Opaque -> Some (path, first, second)
                            | (["Array"; "map"] | ["List"; "map"]), `Opaque, `Function -> Some (path, second, first)
                            | _, (`Function | `Opaque), (`Function | `Opaque) -> None)
                        | ["Belt"; "Array"; "mapWithIndex"], [ _; _ ], [ items; row ] ->
                            Some (path, row, items)
                        | (["Js"; "Array"; "map"] | ["Js"; "Array"; "mapi"]), [ _; _ ], [ items ] ->
                            Option.map
                              (fun row -> (path, row, items))
                              (List.find_map
                                 (fun (label, value) -> match label with Labelled "f" -> Some value | Nolabel | Labelled _ | Optional _ -> None)
                                 arguments)
                        | _ -> None
                      in
                      let swapped row =
                        match row.pexp_desc with
                        | Pexp_function ([ item; index ], None, body) -> Some { row with pexp_desc = Pexp_function ([ index; item ], None, body) }
                        | _ -> None
                      in
                      let mapped =
                        match (shown, given) with
                        | "array", Some ((["Array"; "map"] | ["Stdlib"; "Array"; "map"] | ["Belt"; "Array"; "map"] | ["Js"; "Array"; "map"]), row, items) ->
                            Some (Element.Items, row, self#expression items)
                        | "array", Some ((["Array"; "mapi"] | ["Stdlib"; "Array"; "mapi"] | ["Belt"; "Array"; "mapWithIndex"]), row, items) ->
                            Some (Element.Numbered, row, self#expression items)
                        | "array", Some (["Js"; "Array"; "mapi"], row, items) ->
                            Option.map (fun row -> (Element.Numbered, row, self#expression items)) (swapped row)
                        | "list", Some ((["List"; "map"] | ["Stdlib"; "List"; "map"]), row, items) ->
                            Some (Element.Items, row, [%expr Stdlib.Array.of_list [%e self#expression items]])
                        | _, (Some _ | None) -> None
                      in
                      let ordered =
                        let rec plain expression =
                          match expression.pexp_desc with
                          | Pexp_ident _ -> `Plain
                          | Pexp_field (inner, _) -> plain inner
                          | _ -> `Computed
                        in
                        match (Melhole_typed.Mode.current (), shown, path, arguments, unlabelled) with
                        | Melhole_typed.Mode.Typed, "array", [ "Array"; (("map" | "mapi") as name) ], [ _; _ ], [ first; second ]
                        | Melhole_typed.Mode.Typed, "list", [ "List"; ("map" as name) ], [ _; _ ], [ first; second ] -> (
                            match (shape first, shape second, plain first, plain second) with
                            | `Opaque, `Opaque, `Plain, `Plain ->
                                Some ((match name with "mapi" -> Element.Numbered | _ -> Element.Items), first, second)
                            | (`Function | `Opaque), (`Function | `Opaque), (`Plain | `Computed), (`Plain | `Computed) -> None)
                        | (Melhole_typed.Mode.Typed | Untyped), _, _, _, _ -> None
                      in
                      match (mapped, ordered) with
                      | Some mapped, _ -> `Looped (mapped, match path with [ ("Array" | "List"); _ ] -> Some callee | _ -> None)
                      | None, Some (numbering, first, second) -> `Ordered (callee, numbering, first, second, shown)
                      | None, None -> `Written)
                  | _ -> `Written)
              | _ -> `Written
            in
            let unnumbered (numbering, row, items) =
              match (numbering, row.pexp_desc) with
              | Element.Numbered, Pexp_function ([ { pparam_desc = Pparam_val (Nolabel, None, position); _ }; item ], None, body)
                -> (
                  let by_item = { row with pexp_desc = Pexp_function ([ item ], None, body) } in
                  match Free.of_expression by_item with
                  | Reads read when not (List.exists (fun name -> List.mem name read) (Free.bound position)) ->
                      (Element.Items, by_item, items)
                  | Reads _ | Volatile -> (numbering, row, items))
              | (Element.Items | Element.Numbered), _ -> (numbering, row, items)
            in
            let looped (mapped, opened) =
              let numbering, row, items = unnumbered mapped in
              Option.map
                (fun loop -> Option.fold ~none:loop ~some:(fun callee -> [%expr let _ = [%e callee] in [%e loop]]) opened)
                (Element.loop self#frontend ~loc ~definitions:self#definitions
                   ~view:(fun expression ->
                     match expression.pexp_desc with
                     | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (Lident "React", _); _ }; _ }, _)
                     | Pexp_construct ({ txt = Lident ("::" | "[]"); _ }, _) ->
                         true
                     | _ -> false)
                   ~stable:[]
                   ~render:(fun element -> [%expr React.to_child [%e element]])
                   ~numbering row items)
            in
            match mapping with
            | `Written -> None
            | `Looped found -> looped found
            | `Ordered (callee, numbering, first, second, shown) ->
                let collected items =
                  match shown with "list" -> [%expr Stdlib.Array.of_list [%e self#expression items]] | _ -> self#expression items
                in
                let by_first = looped ((numbering, first, collected second), Some callee) in
                let by_second = looped ((numbering, second, collected first), Some callee) in
                let order answer =
                  let collection value =
                    match Melhole_typed.Answer.view value with
                    | Melhole_typed.Answer.Named { path; _ } when String.equal path shown -> `Collection
                    | Named _ | Function _ | Js_object _ | Object _ | Other -> `Other
                  in
                  let row value =
                    match (numbering, Melhole_typed.Answer.view value) with
                    | Element.Items, Melhole_typed.Answer.Function (Unlabelled, _, _) -> `Row
                    | Element.Numbered, Melhole_typed.Answer.Function (Unlabelled, index, rest) -> (
                        match (Melhole_typed.Answer.view index, Melhole_typed.Answer.view rest) with
                        | Melhole_typed.Answer.Named { path = "int"; _ }, Melhole_typed.Answer.Function (Unlabelled, item, _) -> (
                            match Melhole_typed.Answer.view item with
                            | Melhole_typed.Answer.Named { path = "int"; _ } -> `Other
                            | Named _ | Function _ | Js_object _ | Object _ | Other -> `Row)
                        | _ -> `Other)
                    | (Element.Items | Element.Numbered), _ -> `Other
                  in
                  match Melhole_typed.Answer.view answer with
                  | Melhole_typed.Answer.Function (Unlabelled, first, rest) -> (
                      match Melhole_typed.Answer.view rest with
                      | Melhole_typed.Answer.Function (Unlabelled, second, _) -> (
                          match (row first, collection second, collection first, row second) with
                          | `Row, `Collection, _, _ -> Some `First
                          | _, _, `Collection, `Row -> Some `Second
                          | (`Row | `Other), (`Collection | `Other), (`Collection | `Other), (`Row | `Other) -> None)
                      | Named _ | Function _ | Js_object _ | Object _ | Other -> None)
                  | Named _ | Function _ | Js_object _ | Object _ | Other -> None
                in
                let question, asked = Melhole_typed.Question.expression callee in
                let marker =
                  object
                    inherit Ast_traverse.map as super

                    method! expression expression =
                      match expression == callee with true -> asked | false -> super#expression expression
                  end
                in
                let frontend = self#frontend in
                Some
                  (Melhole_typed.Site.choice
                     (frontend.unwrap loc (frontend.map (marker#expression item)))
                     ~among:(List.filter_map (fun (key, loop) -> Option.map (fun loop -> (key, loop)) loop) [ (`First, by_first); (`Second, by_second) ])
                     ~decide:(fun file -> Option.bind (Melhole_typed.File.answer file question) order)));
      }

    method! attribute attribute =
      match String.equal attribute.attr_name.txt inline_fact with true -> attribute | false -> super#attribute attribute

    val mutable react : opened = Closed

    (** Whether the expression being mapped is the function of an application. *)
    val mutable position : [ `Called | `Value ] = `Value
    val mutable modules : string list = []

    (** The modules this file has bound so far, whose names no longer mean the files of those names. *)
    val mutable bound : string list = []

    val mutable hooks : string list = []
    val mutable custom : (string * Melhole_typed.Question.t Graph.counted Graph.summary) list = []

    (** The props builders the component rewrite made, which call the component's hooks inside, with their labels. *)
    val mutable made : (string * arg_label list) list = []

    (** The labels each component of this file clones, by the names its [makeProps] has here, as the untyped pass sees them. *)
    val mutable clones : (string * string list) list = []

    (** The JSX literals of this file that may reach a clone, as the untyped pass sees them. *)
    val mutable literals : Location.t list = []

    method private summary callee =
      match callee.pexp_desc with
      | Pexp_ident { txt = Lident name; _ } -> List.assoc_opt name custom
      | Pexp_ident { txt = Ldot _ as path; _ } -> (
          match List.assoc_opt (String.concat "." (Longident.flatten_exn path)) custom with
          | Some known -> Some known
          | None ->
              Option.map
                (fun imported ->
                  match imported with
                  | Graph.Counted fact -> Graph.Counted { Graph.fact; values = []; conditions = [] }
                  | Graph.Uncounted -> Graph.Uncounted)
                (imported_hook path))
      | _ -> None

    method private known callee =
      Option.bind (self#summary callee) (fun summary ->
          match summary with Graph.Counted counted -> Some counted | Graph.Uncounted -> None)

    method private remember name summary =
      custom <-
        List.map (fun path -> (String.concat "." (path @ [ name ]), summary))
          (List.init (List.length modules + 1) (fun taken -> List.rev (List.filteri (fun index _ -> index < taken) modules)))
        @ custom

    method! stateful_call callee =
      match (super#stateful_call callee, self#summary callee) with
      | `Stateful, _ | `Pure, Some _ -> `Stateful
      | `Pure, None -> `Pure

    method private custom callee =
      Option.bind (self#known callee) (fun (counted : _ Graph.counted) ->
          match counted.conditions with [] -> Some counted.fact | _ :: _ -> None)

    method private counted callee =
      Option.map
        (fun summary ->
          match summary with
          | Graph.Counted { Graph.fact; conditions = []; _ } -> Graph.Counted fact
          | Graph.Counted { conditions = _ :: _; _ } | Graph.Uncounted -> Graph.Uncounted)
        (self#summary callee)

    method private qualified expression =
      let expression = React_open.qualified expression in
      match react with
      | Closed -> expression
      | Opened ->
          let outer = self#locals in
          (object (inner)
             inherit Hooked_scope.mapper as super

             method! expression expression =
               match expression.pexp_desc with
               | Pexp_apply (({ pexp_desc = Pexp_ident { txt = Lident "##"; _ }; _ } as send), [ (label, target); field ]) ->
                   { expression with pexp_desc = Pexp_apply (send, [ (label, inner#expression target); field ]) }
               | Pexp_ident { txt = Lident name; loc }
                 when (match Melhole_compiler.Hook_name.of_name name with Hook _ -> true | Plain -> false)
                      && List.exists (String.equal name) React_names.values
                      && not (List.mem name inner#locals || List.mem name outer) ->
                   { expression with pexp_desc = Pexp_ident { txt = Ldot (Lident "React", name); loc } }
               | Pexp_ident { txt = Ldot (Lident (("Uncurried" | "Experimental") as owner), name); loc }
                 when match Melhole_compiler.Hook_name.of_name name with Hook _ -> true | Plain -> false ->
                   { expression with pexp_desc = Pexp_ident { txt = Ldot (Ldot (Lident "React", owner), name); loc } }
               | _ -> super#expression expression
           end)
            #expression
            expression

    method! structure items =
      let saved = react and known = hooks and facts = custom in
      let mapped = Hoist.structure self#structure_item items in
      react <- saved;
      hooks <- known;
      custom <-
        List.filter (fun (key, _) -> String.contains key '.')
          (List.filteri (fun index _ -> index < List.length custom - List.length facts) custom)
        @ facts;
      mapped

    method! module_binding binding =
      let saved = modules in
      modules <- Option.fold ~none:modules ~some:(fun name -> name :: modules) binding.pmb_name.txt;
      bound <- Option.fold ~none:bound ~some:(fun name -> name :: bound) binding.pmb_name.txt;
      match super#module_binding binding with
      | mapped ->
          modules <- saved;
          mapped
      | exception error ->
          modules <- saved;
          raise error

    method! structure_item item =
      match item.pstr_desc with
      | Pstr_open { popen_expr = { pmod_desc = Pmod_ident { txt = Lident "React"; _ }; _ }; _ }
      | Pstr_include { pincl_mod = { pmod_desc = Pmod_ident { txt = Lident "React"; _ }; _ }; _ } ->
          react <- Opened;
          item
      | Pstr_module { pmb_name = { txt = Some name; _ }; pmb_expr; _ }
        when (match pmb_expr.pmod_desc with
             | Pmod_ident { txt = Lident "React"; _ } -> true
             | Pmod_structure items ->
                 List.exists
                   (fun inner ->
                     match inner.pstr_desc with
                     | Pstr_include { pincl_mod = { pmod_desc = Pmod_ident { txt = Lident "React"; _ }; _ }; _ } -> true
                     | _ -> false)
                   items
             | _ -> false) ->
          hooks <- name :: hooks;
          super#structure_item item
      | Pstr_primitive description
        when List.exists (fun attribute -> String.equal attribute.attr_name.txt "react.component") description.pval_attributes ->
          Location.raise_errorf ~loc:item.pstr_loc "melact: a [@react.component] external is bound before the JSX rewrite"
      | Pstr_value (flag, bindings) -> (
          let bindings = List.map Cloned.declared bindings in
          literals <- Cloned.literals ~of_component:self#cloned_of bindings @ literals;
          let first_hook expression =
            (object
               inherit [(string * location) option] Ast_traverse.fold as super

               method! expression expression found =
                 match (found, expression.pexp_desc) with
                 | Some _, _ -> found
                 | None, _
                   when List.exists
                          (fun attribute -> String.equal attribute.attr_name.txt "melact.keyed")
                          expression.pexp_attributes ->
                     found
                 | None, Pexp_apply (callee, _) -> (
                     match self#stateful_call callee with
                     | `Stateful -> Some (Pprintast.string_of_expression callee, expression.pexp_loc)
                     | `Pure -> super#expression expression found)
                 | None, _ -> super#expression expression found
             end)
              #expression
              expression None
          in
          let plain binding =
            match (binding.pvb_pat.ppat_desc, binding.pvb_expr.pexp_desc, without_component binding.pvb_attributes) with
            | ( (Ppat_var { txt = name; _ } | Ppat_constraint ({ ppat_desc = Ppat_var { txt = name; _ }; _ }, _)),
                Pexp_function _,
                None )
              when (match Melhole_compiler.Hook_name.of_name name with
                   | Plain -> not (String.equal name "make" || List.mem_assoc name made || String.starts_with ~prefix:"_" name)
                   | Hook _ -> false) ->
                Option.map (fun (hook, at) -> (name, hook, at)) (first_hook binding.pvb_expr)
            | _ -> None
          in
          List.iter
            (fun binding ->
              match (plain binding, Melhole_typed.Mode.current ()) with
              | Some (name, hook, at), Melhole_typed.Mode.Untyped ->
                  Location.raise_errorf ~loc:at
                    "melact: %s calls the hook %s, so it is a hook itself and must run on every render; React's rules \
                     and melact both need its name to start with use (rename it %s), or a call of it is cached like a \
                     plain function's and its hooks get out of order; under staged_pps with -typed, melact-ppx gives it a \
                     hook fact whatever its name"
                    name hook
                    ("use" ^ String.capitalize_ascii name)
              | Some _, Melhole_typed.Mode.Typed | None, _ -> ())
            bindings;
          let bindings, pending =
            List.split
              (List.map
                 (fun binding ->
                   match (binding.pvb_pat.ppat_desc, binding.pvb_expr.pexp_desc) with
                   | Ppat_var { txt = name; loc }, Pexp_function _ -> (
                       match
                         (Melhole_compiler.Hook_name.of_name name, Melhole_typed.Mode.current (), plain binding)
                       with
                       | Plain, Melhole_typed.Mode.Untyped, _ | Plain, Melhole_typed.Mode.Typed, None -> (binding, None)
                       | Hook _, _, _ | Plain, Melhole_typed.Mode.Typed, Some _ -> (
                           let inferred = plain binding in
                           let binding = { binding with pvb_expr = self#qualified binding.pvb_expr } in
                           match Graph.slots ~hooks:self#summary binding.pvb_expr with
                           | Error { loc = at; reason } -> (
                               explained ~loc:at ~name
                                 ("has no hook fact, so a component that calls it is Component.make: " ^ reason);
                               match inferred with
                               | Some _ ->
                                   self#remember name Graph.Uncounted;
                                   ( {
                                       binding with
                                       pvb_pat =
                                         {
                                           binding.pvb_pat with
                                           ppat_attributes =
                                             attribute ~loc ~name:{ loc; txt = uncounted_hook } ~payload:(PStr [])
                                             :: binding.pvb_pat.ppat_attributes;
                                         };
                                     },
                                     None )
                               | None -> (binding, None))
                           | Ok { fact; values = []; conditions = [] } ->
                               explained ~loc ~name
                                 (Printf.sprintf "has a hook fact: %d hook slot%s%s" fact.slots
                                    (match fact.slots with 1 -> "" | _ -> "s")
                                    (match fact.later with
                                    | [] -> ""
                                    | _ :: _ -> ", and calls some arguments only after the render"));
                               self#remember name (Graph.Counted { fact; values = []; conditions = [] });
                               ({ binding with pvb_pat = with_hook_fact ~loc fact binding.pvb_pat }, None)
                           | Ok { fact; values; conditions } ->
                               let asked = ref conditions in
                               let marker =
                                 object
                                   inherit Ast_traverse.map as super

                                   method! expression expression =
                                     match List.memq expression values with
                                     | true ->
                                         let question, expression = Melhole_typed.Question.expression expression in
                                         asked := question :: !asked;
                                         expression
                                     | false -> super#expression expression
                                 end
                               in
                               let expression = marker#expression binding.pvb_expr in
                               self#remember name (Graph.Counted { fact; values = []; conditions = !asked });
                               ({ binding with pvb_expr = expression }, Some (name, fact, !asked))))
                   | _ -> (binding, None))
                 bindings)
          in
          let pending = List.filter_map Fun.id pending in
          let item = { item with pstr_desc = Pstr_value (flag, bindings) } in
          let expanded = List.map self#component bindings in
          let mapped =
            match List.concat_map snd expanded with
            | [] -> super#structure_item item
            | makes -> (
                let loc = item.pstr_loc in
                let cloned file structure =
                  let rec attached structure =
                  List.map
                    (fun item ->
                      match item.pstr_desc with
                      | Pstr_include ({ pincl_mod = { pmod_desc = Pmod_structure inner; _ } as included; _ } as infos) ->
                          { item with pstr_desc = Pstr_include { infos with pincl_mod = { included with pmod_desc = Pmod_structure (attached inner) } } }
                      | Pstr_value (flag, bindings) ->
                          {
                            item with
                            pstr_desc =
                              Pstr_value
                                ( flag,
                                  List.map
                                    (fun binding ->
                                      match (binding.pvb_pat.ppat_desc, Cloned.labels file binding.pvb_loc) with
                                      | Ppat_var { txt; _ }, (_ :: _ as labels) when List.mem txt (List.map snd !Cloned.components) ->
                                          {
                                            binding with
                                            pvb_pat =
                                              { binding.pvb_pat with ppat_attributes = Cloned.fact ~loc labels :: binding.pvb_pat.ppat_attributes };
                                          }
                                      | _, ([] | _ :: _) -> binding)
                                    bindings );
                          }
                      | _ -> item)
                    structure
                  in
                  attached structure
                in
                match
                  Melhole_typed.Site.items
                    [ { item with pstr_desc = Pstr_value (flag, List.map fst expanded) } ]
                    ~decide:cloned
                with
                | sited ->
                    super#structure_item (pstr_include ~loc (include_infos ~loc (pmod_structure ~loc (sited @ makes)))))
          in
          let decide file structure =
            let fact name =
              Option.bind
                (List.find_opt (fun (pending, _, _) -> String.equal pending name) pending)
                (fun (_, fact, conditions) ->
                  match
                    List.find_opt
                      (fun question ->
                        match Option.map Melhole_typed.Answer.view (Melhole_typed.File.answer file question) with
                        | Some (Named _ | Js_object _) -> false
                        | Some (Function _ | Object _ | Other) | None -> true)
                      conditions
                  with
                  | None -> Some fact
                  | Some _ -> None)
            in
            let rec attached structure =
              List.map
                (fun item ->
                  match item.pstr_desc with
                  | Pstr_value (flag, bindings) ->
                      {
                        item with
                        pstr_desc =
                          Pstr_value
                            ( flag,
                              List.map
                                (fun binding ->
                                  match binding.pvb_pat.ppat_desc with
                                  | Ppat_var { txt; loc } ->
                                      Option.fold ~none:binding
                                        ~some:(fun fact -> { binding with pvb_pat = with_hook_fact ~loc fact binding.pvb_pat })
                                        (fact txt)
                                  | _ -> binding)
                                bindings );
                      }
                  | Pstr_include ({ pincl_mod = { pmod_desc = Pmod_structure inner; _ } as included; _ } as infos) ->
                      {
                        item with
                        pstr_desc =
                          Pstr_include { infos with pincl_mod = { included with pmod_desc = Pmod_structure (attached inner) } };
                      }
                  | _ -> item)
                structure
            in
            attached structure
          in
          match pending with
          | [] -> mapped
          | _ :: _ -> (
              match Melhole_typed.Site.items [ mapped ] ~decide with
              | [ sited ] -> sited
              | sited -> pstr_include ~loc:mapped.pstr_loc (include_infos ~loc:mapped.pstr_loc (pmod_structure ~loc:mapped.pstr_loc sited))))
      | _ -> super#structure_item item

    method! signature items =
      List.concat_map
        (fun item ->
          match item.psig_desc with
          | Psig_value description ->
              Option.fold
                ~none:[ super#signature_item item ]
                ~some:(fun _ ->
                  let loc = item.psig_loc in
                  let name = description.pval_name.txt in
                  let rec labels typ =
                    match typ.ptyp_desc with
                    | Ptyp_arrow (((Labelled _ | Optional _) as label), _, result) -> label :: labels result
                    | _ -> []
                  in
                  let props = labelled_props ~loc (labels description.pval_type) in
                  let rec given typ =
                    match typ.ptyp_desc with
                    | Ptyp_arrow (((Labelled _ | Optional _) as label), argument, result) ->
                        ptyp_arrow ~loc label argument (given result)
                    | _ -> [%type: ?key:string -> unit -> [%t props]]
                  in
                  [
                    psig_value ~loc
                      (value_description ~loc ~name:{ loc; txt = props_name name }
                         ~type_:(given (with_unit description.pval_type)) ~prim:[]);
                    psig_value ~loc
                      (value_description ~loc ~name:{ loc; txt = name } ~type_:[%type: [%t props] -> React.element]
                         ~prim:(match !declaring with Interface_file -> [] | Inline_signature -> [ "%identity" ]));
                  ])
                (without_component description.pval_attributes)
          | _ -> [ super#signature_item item ])
        items

    method private component binding =
      Option.fold ~none:(binding, [])
        ~some:(fun attributes ->
          let loc = binding.pvb_loc in
          let file =
            String.capitalize_ascii
              (Filename.remove_extension (Filename.basename loc.loc_start.pos_fname))
          in
          let name =
            match binding.pvb_pat.ppat_desc with
            | Ppat_var { txt; _ } | Ppat_constraint ({ ppat_desc = Ppat_var { txt; _ }; _ }, _)
              ->
                txt
            | _ ->
                Location.raise_errorf ~loc
                  "melact: [@react.component] needs a plain name, like make"
          in
          let labels, props, builder =
            component ~loc ~name:(String.concat "." ((file :: List.rev modules) @ [ name ])) ~hooks:self#custom ~summary:self#counted
              ~order:
                (match (!hook_order, opts_out_of_hook_order binding.pvb_attributes) with
                | Checked, false -> Checked
                | Unchecked, (true | false) | Checked, true -> Unchecked)
              (self#qualified binding.pvb_expr)
          in
          made <- (props_name name, labels) :: made;
          Cloned.components := (binding.pvb_loc, props_name name) :: !Cloned.components;
          (match Cloned.candidates ~of_component:self#cloned_of (self#qualified binding.pvb_expr) with
          | [] -> ()
          | labels ->
              clones <-
                List.map (fun prefix -> (String.concat "." (prefix @ [ props_name name ]), labels))
                  (List.init (List.length modules + 1) (fun taken -> List.rev (List.filteri (fun index _ -> index < taken) modules)))
                @ clones);
          ( {
              binding with
              pvb_pat = pvar ~loc (props_name name);
              pvb_attributes = List.filter (fun attribute -> not (String.equal attribute.attr_name.txt inline_fact)) attributes;
              pvb_expr = builder;
            },
            [
              pstr_primitive ~loc
                {
                  (value_description ~loc ~name:{ loc; txt = name }
                     ~type_:[%type: [%t props] -> React.element]
                     ~prim:[ "%identity" ])
                  with
                  pval_attributes = List.filter (fun attribute -> String.equal attribute.attr_name.txt inline_fact) attributes;
                };
            ] ))
        (without_component binding.pvb_attributes)

    method! expression expression =
      let loc = expression.pexp_loc in
      let here = position in
      position <- `Value;
      match (Element.without_jsx expression.pexp_attributes, List.find_opt (fun at -> Location.compare at loc = 0) literals) with
      | Some _, Some _ ->
          literals <- List.filter (fun at -> Location.compare at loc <> 0) literals;
          position <- here;
          Option.fold ~none:(self#expression expression)
            ~some:(fun clonable ->
              let clonable = self#expression clonable in
              position <- here;
              Melhole_typed.Site.choice clonable
                ~among:[ (`Plain, self#expression expression) ]
                ~decide:(fun file ->
                  Option.fold ~none:(Some `Plain) ~some:(fun _ -> None)
                    (List.find_opt (fun at -> Location.compare at loc = 0) (Cloned.kept file))))
            (self#clonable_literal expression)
      | (Some _ | None), (Some _ | None) ->
      match expression.pexp_desc with
      | Pexp_apply (({ pexp_desc = Pexp_ident { txt = Lident "##"; _ }; _ } as send), [ (label, target); field ]) ->
          { expression with pexp_desc = Pexp_apply (send, [ (label, self#expression target); field ]) }
      | Pexp_ident { txt = Ldot (Lident "React", name) | Lident name; _ }
        when List.exists (String.equal name) keyed_hooks
             && (match (expression.pexp_desc, react) with
                | Pexp_ident { txt = Ldot _; _ }, _ -> true
                | Pexp_ident { txt = Lident _; _ }, Opened -> not (List.mem name self#locals)
                | _ -> false) ->
          self#keyed expression
      | Pexp_ident { txt = Ldot (Ldot (Lident "React", "Experimental"), name); _ }
        when List.exists (String.equal name) experimental_hooks ->
          self#keyed expression
      | Pexp_ident { txt = Ldot (Lident "Experimental", name); _ }
        when List.exists (String.equal name) experimental_hooks && (match react with Opened -> true | Closed -> false) ->
          self#keyed expression
      | Pexp_ident { txt = Ldot (Ldot (Lident "React", "Uncurried"), name); _ } when List.exists (String.equal name) keyed_hooks ->
          self#keyed expression
      | Pexp_ident { txt = Ldot (Lident "Uncurried", name); _ }
        when List.exists (String.equal name) keyed_hooks && (match react with Opened -> true | Closed -> false) ->
          self#keyed expression
      | Pexp_ident { txt = Ldot (Lident owner, name); _ }
        when List.exists (String.equal name) keyed_hooks
             && (List.mem owner hooks || List.mem owner !hook_modules) ->
          self#keyed expression
      | Pexp_ident { txt = Ldot (owner, name) as hook; _ }
        when List.exists (String.equal name) keyed_hooks
             && (match Longident.flatten_exn owner with
                | file :: _ -> not (List.mem file bound)
                | [] -> false
                | exception Invalid_argument _ -> false)
             (* A hook of another file, as of a module that includes React: its type there says whether it takes its
                call site's key first, as React's own do. *)
             && (match imported hook with
                | Some (environment, description) -> (
                    match Melhole_typed.Answer.view (Melhole_typed.Answer.make environment description.val_type) with
                    | Melhole_typed.Answer.Function (Melhole_typed.Answer.Unlabelled, key, _) -> (
                        match Melhole_typed.Answer.view key with
                        | Melhole_typed.Answer.Named { path = "Melact_runtime__Hook.key" | "Melact_server__Hook.key"; _ } -> true
                        | Melhole_typed.Answer.Named _ | Melhole_typed.Answer.Function _ | Melhole_typed.Answer.Js_object _
                        | Melhole_typed.Answer.Object _ | Melhole_typed.Answer.Other ->
                            false)
                    | Melhole_typed.Answer.Function ((Melhole_typed.Answer.Labelled _ | Melhole_typed.Answer.Optional _), _, _)
                    | Melhole_typed.Answer.Named _ | Melhole_typed.Answer.Js_object _ | Melhole_typed.Answer.Object _
                    | Melhole_typed.Answer.Other ->
                        false)
                | None -> false) ->
          self#keyed expression
      | Pexp_open ({ popen_expr = { pmod_desc = Pmod_ident { txt = Lident "React"; _ }; _ }; _ }, _) ->
          let saved = react in
          react <- Opened;
          let mapped = super#expression expression in
          react <- saved;
          mapped
      | Pexp_apply
          ( { pexp_desc = Pexp_ident { txt = Ldot (Lident "Js", "import"); _ }; _ },
            [ (Nolabel, ({ pexp_desc = Pexp_ident { txt = Ldot (path, name) as component; _ }; _ } as imported)) ] )
        when String.equal name (String.uncapitalize_ascii name)
             && (match !Element.output with Element.Client_only | Element.Hydratable -> true | Element.Server -> false) ->
          let builder = Ldot (path, props_name name) in
          let question, asked = Melhole_typed.Question.expression imported in
          Melhole_typed.Site.expression
            { expression with pexp_desc = Pexp_apply ([%expr Js.import], [ (Nolabel, asked) ]) }
            ~decide:(fun file escaped ->
              Option.fold ~none:escaped
                ~some:(fun labels ->
                  [%expr
                    Js.Promise.then_
                      (fun __melact_built ->
                        Js.Promise.resolve (fun __melact_props ->
                            [%e pexp_ident ~loc { loc; txt = component }]
                              (React.called_with __melact_props (fun __melact_object ->
                                   [%e from_object ~loc [%expr __melact_built] labels]))))
                      (Js.import [%e pexp_ident ~loc { loc; txt = builder }])])
                (Option.bind (Melhole_typed.File.answer file question) (fun answer -> Typed.builder_labels answer builder)))
      | Pexp_apply (({ pexp_desc = Pexp_ident { txt; _ }; _ } as callee), arguments)
        when String.equal (Longident.last_exn txt) "cloneElement"
             && not (List.exists (fun attribute -> String.equal attribute.attr_name.txt "melact.keyed") expression.pexp_attributes) ->
          let question, asked = Melhole_typed.Question.expression callee in
          Melhole_typed.Site.expression
            { expression with pexp_desc = Pexp_apply (asked, List.map (fun (label, argument) -> (label, self#expression argument)) arguments) }
            ~decide:(fun file escaped ->
              match
                ( List.exists (fun at -> Location.compare at loc = 0) (Cloned.plain file),
                  Option.bind (Melhole_typed.File.answer file question) (fun answer ->
                      Option.bind (Ocaml_common.Longident.unflatten (Longident.flatten_exn txt)) (fun name ->
                          match Ocaml_common.Env.find_value_by_name name answer.Melhole_typed.Answer.env with
                          | exception Not_found -> None
                          | path, _ -> Some (Ocaml_common.Path.name (Ocaml_common.Env.normalize_value_path None answer.Melhole_typed.Answer.env path)))),
                  escaped.pexp_desc )
              with
              | false, Some "React.cloneElement", Pexp_apply (_, given) -> { escaped with pexp_desc = Pexp_apply ([%expr React.cloneElementUntraced], given) }
              | (true | false), _, _ -> escaped)
      | Pexp_apply (callee, arguments)
        when List.exists (fun attribute -> String.equal attribute.attr_name.txt Lazy_import.lazy_props) expression.pexp_attributes ->
          Melhole_typed.Site.expression
            {
              expression with
              pexp_desc = Pexp_apply (callee, List.map (fun (label, argument) -> (label, self#expression argument)) arguments);
              pexp_attributes =
                List.filter (fun attribute -> not (String.equal attribute.attr_name.txt Lazy_import.lazy_props)) expression.pexp_attributes;
            }
            ~decide:(fun _ escaped ->
              match escaped.pexp_desc with
              | Pexp_apply (_, given) ->
                  [%expr
                    React.lazy_props
                      [%e
                        pexp_apply ~loc [%expr Melact_lazy.props]
                          (List.filter (fun (label, _) -> match label with Labelled _ | Optional _ -> true | Nolabel -> false) given
                          @ [ (Nolabel, [%expr ()]) ])]]
              | _ -> escaped)
      | Pexp_apply (callee, arguments)
        when List.exists (fun attribute -> String.equal attribute.attr_name.txt "melact.keyed") expression.pexp_attributes ->
          {
            expression with
            pexp_desc = Pexp_apply (callee, List.map (fun (label, argument) -> (label, self#expression argument)) arguments);
            pexp_attributes = [];
          }
      | Pexp_apply (callee, arguments) -> (
          match (Element.without_jsx expression.pexp_attributes, callee.pexp_desc) with
          | None, Pexp_ident { txt; _ } ->
              let taking =
                match (txt, react) with
                | Ldot (Lident "React", name), _ | Lident name, Opened -> (
                    match (name, arguments, !Element.output) with
                    | ( ("createElement" | "jsx" | "jsxs"),
                        [ (Nolabel, { pexp_desc = Pexp_ident { txt = Lident component; _ }; _ }); (Nolabel, given) ],
                        (Element.Client_only | Element.Hydratable) )
                      when List.mem_assoc (props_name component) made
                           && (match given.pexp_desc with
                              | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Lident builder; _ }; _ }, _) -> not (String.equal builder (props_name component))
                              | _ -> true) ->
                        `Object_props (component, List.assoc (props_name component) made, given)
                    | ( ( "createElement" | "createElementVariadic" | "jsx" | "jsxs" | "jsxKeyed" | "jsxsKeyed" | "memo" | "memoCustomCompareProps"
                        | "component" ),
                        _,
                        _ ) ->
                        `Component
                    | _ -> `Other)
                | Lident _, Closed | Ldot _, _ | Lapply _, _ -> `Other
              in
              position <- `Called;
              (match taking with
              | `Object_props (component, labels, given) ->
                  [%expr
                    let __melact_object = [%e self#expression given] in
                    [%e evar ~loc component] [%e from_object ~loc (evar ~loc (props_name component)) labels]]
              | `Other -> super#expression expression
              | `Component ->
                  super#expression
                    {
                      expression with
                      pexp_desc =
                        Pexp_apply
                          ( callee,
                            List.mapi
                              (fun index (label, argument) ->
                                match (index, argument.pexp_desc) with
                                | 0, Pexp_ident _ ->
                                    (label, { argument with pexp_attributes = attribute ~loc ~name:{ loc; txt = taken } ~payload:(PStr []) :: argument.pexp_attributes })
                                | _ -> (label, argument))
                              arguments );
                    })
          | None, _ -> super#expression expression
          | Some attributes, Pexp_ident { txt = Lident tag; _ } ->
              Element.lowercase self#frontend ~loc ~attributes tag arguments
          | Some _, Pexp_ident { txt = Ldot (path, name); _ } ->
              self#uppercase ~loc
                ~given:
                  (match List.exists (fun attribute -> String.equal attribute.attr_name.txt overridden) expression.pexp_attributes with
                  | true -> `Overridden
                  | false -> `Own)
                path
                (match name with "createElement" -> "make" | other -> other)
                arguments
          | Some _, _ -> Location.raise_errorf ~loc "melact: JSX needs a tag or a module name")
      | Pexp_construct ({ txt = Lident ("[]" | "::"); _ }, _) -> (
          match Element.without_jsx expression.pexp_attributes with
          | Some _ ->
              Element.fragment self#frontend ~loc
                (Option.value ~default:[] (Element.list_items expression))
          | None -> super#expression expression)
      | Pexp_ident _ when List.exists (fun attribute -> String.equal attribute.attr_name.txt taken) expression.pexp_attributes ->
          { expression with pexp_attributes = List.filter (fun attribute -> not (String.equal attribute.attr_name.txt taken)) expression.pexp_attributes }
      | Pexp_ident { txt; _ } -> (
          let builder =
            match txt with
            | Ldot (path, name) when String.equal name (String.uncapitalize_ascii name) -> Some (Ldot (path, props_name name))
            | Lident name when List.mem_assoc (props_name name) made -> Some (Lident (props_name name))
            | Ldot _ | Lident _ | Lapply _ -> None
          in
          match (here, !Element.output, builder) with
          | `Value, (Element.Client_only | Element.Hydratable), Some builder ->
              let question, asked = Melhole_typed.Question.expression expression in
              Melhole_typed.Site.expression asked ~decide:(fun file escaped ->
                  Option.fold ~none:escaped
                    ~some:(fun labels ->
                      [%expr
                        fun __melact_props ->
                          [%e escaped]
                            (React.called_with __melact_props (fun __melact_object ->
                                 [%e from_object ~loc (pexp_ident ~loc { loc; txt = builder }) labels]))])
                    (Option.bind (Melhole_typed.File.answer file question) (fun answer -> Typed.builder_labels answer builder)))
          | (`Value | `Called), (Element.Server | Element.Client_only | Element.Hydratable), (Some _ | None) -> super#expression expression)
      | _ -> super#expression expression

    method private keyed expression =
      let loc = expression.pexp_loc in
      pexp_apply ~loc expression
        [
          ( Nolabel,
            match !Element.output with
            | Element.Server ->
                [%expr
                  Melact_server.Hook.unchecked
                    [%e Hoist.hoist ~loc ~unused:Hoist.Kept "hook" [%expr (Melact_server.Hook.key () : unit Melact_server.Hook.key)]]]
            | Element.Client_only | Element.Hydratable ->
                [%expr
                  Melact_runtime.Hook.unchecked
                    [%e Hoist.hoist ~loc ~unused:Hoist.Kept "hook" [%expr (Melact_runtime.Hook.key () : unit Melact_runtime.Hook.key)]]] );
        ]

    method private foreign_child ~engine child =
      let dom_name name =
        let name =
          match String.length name > 1 && name.[String.length name - 1] = '_' with
          | true -> String.sub name 0 (String.length name - 1)
          | false -> name
        in
        match String.length name > 4 && String.sub name 0 4 = "aria" && Char.uppercase_ascii name.[4] = name.[4] with
        | true -> "aria-" ^ String.lowercase_ascii (String.sub name 4 (String.length name - 4))
        | false -> name
      in
      let loc = child.pexp_loc in
      match (Element.without_jsx child.pexp_attributes, child.pexp_desc) with
      | Some _, Pexp_apply ({ pexp_desc = Pexp_ident { txt = Lident tag; _ }; _ }, arguments) ->
          let props =
            List.filter_map
              (fun (label, value) ->
                match label with
                | Labelled "children" | Nolabel -> None
                | Labelled name | Optional name ->
                    Some (pexp_tuple ~loc [ estring ~loc (dom_name name); [%expr [%e bridge ~loc engine "value"] [%e self#expression value]] ]))
              arguments
          in
          let children =
            List.concat_map
              (fun (label, value) ->
                match label with
                | Labelled "children" -> List.map (self#foreign_child ~engine) (Option.value ~default:[ value ] (Element.list_items value))
                | Labelled _ | Optional _ | Nolabel -> [])
              arguments
          in
          [%expr [%e bridge ~loc engine "host"] [%e estring ~loc tag] [%e pexp_array ~loc props] [%e pexp_array ~loc children]]
      | Some _, Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (path, name); _ }; _ }, arguments)
        when foreign path (match name with "createElement" -> "make" | other -> other) <> `Melact ->
          let name = match name with "createElement" -> "make" | other -> other in
          (match foreign path name with
          | `Foreign nested when nested = engine ->

            [%expr
              [%e bridge ~loc engine "element"]
                [%e pexp_ident ~loc { loc; txt = Ldot (path, foreign_name name) }]
                [%e pexp_apply ~loc (pexp_ident ~loc { loc; txt = Ldot (path, props_name name) }) (self#foreign_props ~loc ~engine arguments @ [ (Nolabel, [%expr ()]) ])]]
          | `Foreign _ | `Melact -> [%expr [%e bridge ~loc engine "content"] [%e self#expression child]])
      | Some _, Pexp_construct ({ txt = Lident ("[]" | "::"); _ }, _) ->
          [%expr [%e bridge ~loc engine "many"] [%e pexp_array ~loc (List.map (self#foreign_child ~engine) (Option.value ~default:[] (Element.list_items child)))]]
      | _, Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (Lident "React", "string"); _ }; _ }, [ (Nolabel, text) ]) ->
          [%expr [%e bridge ~loc engine "value"] ([%e self#expression text] : string)]
      | _, Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (Lident "React", "array"); _ }; _ }, [ (Nolabel, items) ]) ->
          [%expr [%e bridge ~loc engine "many"] (Stdlib.Array.map [%e bridge ~loc engine "content"] [%e self#expression items])]
      | _, Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (Lident "React", "list"); _ }; _ }, [ (Nolabel, items) ]) ->
          [%expr [%e bridge ~loc engine "many"] (Stdlib.Array.of_list (Stdlib.List.map [%e bridge ~loc engine "content"] [%e self#expression items]))]
      | _, Pexp_ident { txt = Ldot (Lident "React", "null"); _ } -> [%expr [%e bridge ~loc engine "value"] Js.null]
      | _, Pexp_match (target, cases) ->
          { child with pexp_desc = Pexp_match
                  ( self#expression target,
                    List.map
                      (fun case ->
                        { case with pc_guard = Option.map self#expression case.pc_guard; pc_rhs = self#foreign_child ~engine case.pc_rhs })
                      cases );
          }
      | _, Pexp_ifthenelse (test, yes, Some no) ->
          { child with pexp_desc = Pexp_ifthenelse (self#expression test, self#foreign_child ~engine yes, Some (self#foreign_child ~engine no)) }
      | _ -> [%expr [%e bridge ~loc engine "content"] [%e self#expression child]]

    method private foreign_props ~loc ~engine arguments =
      List.concat_map
        (fun (label, value) ->
          match (label, Element.list_items value) with
          | Nolabel, _ | Labelled "children", Some [] -> []
          | Labelled "children", Some [ only ] -> [ (label, [%expr [%e bridge ~loc engine "as_element"] [%e self#foreign_child ~engine only]]) ]
          | Labelled "children", Some items ->
              [ (label, [%expr [%e bridge ~loc engine "as_element"] ([%e bridge ~loc engine "many"] [%e pexp_array ~loc (List.map (self#foreign_child ~engine) items)])]) ]
          | (Labelled _ | Optional _), _ -> [ (label, self#expression value) ])
        arguments

    method private uppercase ~loc ~given path name arguments =
      match foreign path name with
      | `Foreign engine ->
          let key =
            List.find_map (fun (label, value) -> match label with Labelled "key" -> Some (self#expression value) | _ -> None) arguments
          in
          let call =
            pexp_apply ~loc
              (pexp_ident ~loc { loc; txt = Ldot (path, name) })
              [
                ( Nolabel,
                  pexp_apply ~loc (pexp_ident ~loc { loc; txt = Ldot (path, props_name name) })
                    (self#foreign_props ~loc ~engine (List.filter (fun (label, _) -> match label with Labelled "key" -> false | _ -> true) arguments)
                    @ [ (Nolabel, [%expr ()]) ]) );
              ]
          in
          Option.fold ~none:call
            ~some:(fun key -> [%expr React.of_child (Melhole.View.with_key ([%e key] : string) [%e unwrap ~loc call])])
            key
      | `Melact -> self#melact_uppercase ~loc ~given path name arguments

    method private cloned_of builder =
      Option.value ~default:(Cloned.imported builder) (List.assoc_opt (String.concat "." (Longident.flatten_exn builder)) clones)

    method private clonable expression =
      let found = ref `None in
      let rewritten =
        (object
           inherit Ast_traverse.map as super

           method! expression inner =
             match Option.map (fun _ -> self#clonable_literal inner) (Element.without_jsx inner.pexp_attributes) with
             | Some (Some clonable) ->
                 found := `Some;
                 clonable
             (* A fragment's items are what [React.Children] reads through it. *)
             | Some None -> (match Element.list_items inner with Some _ -> super#expression inner | None -> inner)
             | None -> super#expression inner
        end)
          #expression
          expression
      in
      match !found with `Some -> Some rewritten | `None -> None

    method private clonable_literal item =
      let loc = item.pexp_loc in
      match (Element.without_jsx item.pexp_attributes, item.pexp_desc) with
      | Some _, Pexp_apply ({ pexp_desc = Pexp_ident { txt = Lident tag; _ }; _ }, arguments) ->
          let props =
            List.filter (fun (label, _) -> match label with Labelled "children" | Nolabel -> false | Labelled _ | Optional _ -> true) arguments
          and kids =
            List.concat_map
              (fun (label, value) ->
                match label with
                | Labelled "children" -> Option.value ~default:[ value ] (Element.list_items value)
                | Labelled _ | Optional _ | Nolabel -> [])
              arguments
          in
          Some
            [%expr
              React.clonable (fun __melact_overrides ->
                  let __melact_kids = [%e pexp_array ~loc kids] in
                  ReactDOM.createElement [%e estring ~loc tag]
                    ~props:
                      (React.describing
                         (React.overridden [%e pexp_apply ~loc [%expr ReactDOM.domProps] (props @ [ (Nolabel, [%expr ()]) ])] __melact_overrides)
                         __melact_kids)
                    __melact_kids)]
      | Some _, Pexp_apply (({ pexp_desc = Pexp_ident { txt = Ldot (_, "createElement"); _ }; _ } as callee), arguments) ->
          Some
            [%expr
              React.clonable (fun __melact_overrides ->
                  [%e
                    {
                      item with
                      pexp_attributes = attribute ~loc ~name:{ loc; txt = overridden } ~payload:(PStr []) :: item.pexp_attributes;
                      pexp_desc =
                        Pexp_apply
                          ( callee,
                            List.map
                              (fun (label, value) ->
                                match label with
                                | Labelled ("key" | "children") | Nolabel -> (label, value)
                                | Labelled name ->
                                    ( label,
                                      [%expr
                                        match React.overriding __melact_overrides [%e estring ~loc name] with
                                        | Some __melact_given -> __melact_given
                                        | None -> [%e value]] )
                                | Optional name ->
                                    ( label,
                                      [%expr
                                        match React.overriding_optional __melact_overrides [%e estring ~loc name] with
                                        | Some __melact_given -> __melact_given
                                        | None -> [%e value]] ))
                              arguments );
                    }])]
      | _ -> None

    method private melact_uppercase ~loc ~given:origin path name arguments =
      let key =
        List.find_map
          (fun (label, value) ->
            match label with
            | Labelled "key" -> Some (self#expression value)
            | Labelled _ | Optional _ | Nolabel -> None)
          arguments
      in
      let builder = Ldot (path, props_name name) in
      let nominated = self#cloned_of builder in
      let question, asked = Melhole_typed.Question.expression (pexp_ident ~loc { loc; txt = builder }) in
      let cloned_by file =
        Option.value ~default:[]
          (Option.bind (Melhole_typed.File.answer file question) (fun answer ->
               Option.bind (Ocaml_common.Longident.unflatten (Longident.flatten_exn builder)) (fun found ->
                   match Ocaml_common.Env.find_value_by_name found answer.Melhole_typed.Answer.env with
                   | exception Not_found -> None
                   | _, description -> Some (Cloned.known file description))))
      in
      let given label value =
        match (List.mem label nominated, self#clonable value) with
        | true, Some clonable ->
            Melhole_typed.Site.choice (self#expression clonable)
              ~among:[ (`Plain, self#expression value) ]
              ~decide:(fun file -> match List.mem label (cloned_by file) with true -> None | false -> Some `Plain)
        | (true | false), (Some _ | None) -> self#expression value
      in
      let unprepared =
        List.filter_map
          (fun (label, value) ->
            match label with
            | (Labelled name | Optional name)
              when (not (List.mem name nominated))
                   && List.exists
                        (fun item -> Option.is_some (Element.without_jsx item.pexp_attributes))
                        (Option.value ~default:[ value ] (Element.list_items value)) ->
                Some name
            | Labelled _ | Optional _ | Nolabel -> None)
          arguments
      in
      let passed =
        List.concat_map
          (fun (label, value) ->
            match (label, Element.list_items value) with
            | Labelled "key", _ | Nolabel, _ -> []
            | Labelled "children", Some [] -> []
            | Labelled "children", Some [ only ] -> [ (label, given "children" only) ]
            | Labelled "children", Some items ->
                [
                  ( label,
                    [%expr React.array [%e pexp_array ~loc (List.map (given "children") items)]]
                  );
                ]
            | (Labelled named | Optional named), _ -> [ (label, given named value) ])
          arguments
      in
      let call =
        match origin with
        | `Own ->
            pexp_apply ~loc (pexp_ident ~loc { loc; txt = Ldot (path, name) }) [ (Nolabel, pexp_apply ~loc asked (passed @ [ (Nolabel, [%expr ()]) ])) ]
        | `Overridden ->
            let component, made = Melhole_typed.Question.expression (pexp_ident ~loc { loc; txt = Ldot (path, name) }) in
            Melhole_typed.Site.expression
              (pexp_apply ~loc made [ (Nolabel, pexp_apply ~loc asked (passed @ [ (Nolabel, [%expr ()]) ])) ])
              ~decide:(fun file escaped ->
                match (Option.bind (Melhole_typed.File.answer file component) (fun answer -> Typed.builder_labels answer builder), escaped.pexp_desc) with
                | Some labels, Pexp_apply (made, [ (Nolabel, ({ pexp_desc = Pexp_apply (builder, given); _ } as props)) ]) ->
                    let named = List.filter_map (fun (label, _) -> match label with Labelled name | Optional name -> Some name | Nolabel -> None) given in
                    let missing =
                      List.filter_map
                        (fun label ->
                          match label with
                          | Optional name when not (String.equal name "key" || List.mem name named) ->
                              Some (label, [%expr Stdlib.Option.join (React.overriding_optional __melact_overrides [%e estring ~loc name])])
                          | Optional _ | Labelled _ | Nolabel -> None)
                        labels
                    in
                    let names =
                      pexp_array ~loc
                        (List.filter_map
                           (fun label -> match label with Labelled name | Optional name -> Some (estring ~loc name) | Nolabel -> None)
                           labels)
                    in
                    {
                      escaped with
                      pexp_desc =
                        Pexp_apply
                          ( made,
                            [ (Nolabel, { props with pexp_desc = Pexp_apply ([%expr React.recording [%e names] [%e builder]], missing @ given) }) ] );
                    }
                | (Some _ | None), _ -> escaped)
      in
      let call =
        match unprepared with
        | [] -> call
        | _ :: _ ->
            Melhole_typed.Site.expression call ~decide:(fun file escaped ->
                match List.filter (fun label -> List.mem label (cloned_by file)) unprepared with
                | [] -> escaped
                | missed :: _ ->
                    Location.raise_errorf ~loc
                      "melact: %s clones the elements given as ~%s, which melact-ppx could not see before typing, so they were not \
                       compiled to be cloned: if the component is reached through an open or a module alias, name it by its \
                       module here"
                      (String.concat "." (Longident.flatten_exn path)) missed)
      in
      Option.fold ~none:call
        ~some:(fun key ->
          match !Element.output with
          | Element.Server -> [%expr ignore ([%e key] : string); [%e call]]
          | Element.Client_only | Element.Hydratable -> [%expr React.keyed ([%e key] : string) [%e call]])
        key
  end

let structure items =
  Cloned.components := [];
  Cloned.nominate ~props:props_name items;
  let items = Melhole_compiler.Interpolation.expanded items in
  let loc = Location.none in
  let calls_hook bearing expression =
    let finder =
      object
        inherit [[ `Hooked | `Pure ]] Ast_traverse.fold as super

        method! expression expression found =
          match (found, expression.pexp_desc) with
          | `Hooked, _ -> `Hooked
          | `Pure, Pexp_ident { txt; _ } -> (
              match
                ( Melhole_compiler.Hook_name.of_name (Longident.last_exn txt),
                  List.mem (String.concat "." (Longident.flatten_exn txt)) bearing,
                  txt )
              with
              | Hook _, _, _ | Plain, true, _ -> `Hooked
              | Plain, false, Ldot _ -> Option.fold ~none:`Pure ~some:(fun _ -> `Hooked) (imported_hook txt)
              | Plain, false, (Lident _ | Lapply _) -> `Pure
              | exception Invalid_argument _ -> `Pure)
          | `Pure, _ -> super#expression expression found
      end
    in
    finder#expression expression `Pure
  in
  let bearing =
    let rec gather prefix items found =
      List.fold_left
        (fun found item ->
          match item.pstr_desc with
          | Pstr_value (_, bindings) ->
              List.fold_left
                (fun found binding ->
                  match (binding.pvb_pat.ppat_desc, calls_hook found binding.pvb_expr) with
                  | (Ppat_var { txt; _ } | Ppat_constraint ({ ppat_desc = Ppat_var { txt; _ }; _ }, _)), `Hooked ->
                      List.init (List.length prefix + 1) (fun dropped ->
                          String.concat "." (List.filteri (fun index _ -> index >= dropped) prefix @ [ txt ]))
                      @ found
                  | _, (`Hooked | `Pure) -> found)
                found bindings
          | Pstr_module { pmb_name = { txt = Some name; _ }; pmb_expr = { pmod_desc = Pmod_structure inner; _ }; _ } ->
              gather (prefix @ [ name ]) inner found
          | _ -> found)
        found items
    in
    gather [] items []
  in
  let hooked expression = calls_hook bearing expression in
  let jsx expression = Option.is_some (Element.without_jsx expression.pexp_attributes) in
  let inlinable item =
    match item.pstr_desc with
    | Pstr_value (Nonrecursive, [ binding ])
      when Option.is_some (without_component binding.pvb_attributes)
           && (match binding.pvb_pat.ppat_desc with Ppat_var { txt = "make"; _ } -> true | _ -> false) -> (
        let rec unmemo expression =
          match expression.pexp_desc with
          | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (Lident "React", "memo"); _ }; _ }, [ (Nolabel, inner) ]) ->
              unmemo inner
          | _ -> expression
        in
        match (unmemo binding.pvb_expr).pexp_desc with
        | Pexp_function (params, None, Pfunction_body body) -> (
            let props =
              List.filter_map
                (fun param ->
                  match param.pparam_desc with
                  | Pparam_val (Labelled label, None, { ppat_desc = Ppat_var { txt; _ }; _ })
                    when not (List.mem label [ "key"; "children"; "ref" ]) ->
                      Some (`Prop (label, txt))
                  | Pparam_val (Nolabel, None, { ppat_desc = Ppat_construct ({ txt = Lident "()"; _ }, None); _ }) -> Some `Unit
                  | Pparam_val _ | Pparam_newtype _ -> Some `Other)
                params
            in
            let named = List.filter_map (fun prop -> match prop with `Prop pair -> Some pair | `Unit | `Other -> None) props in
            match
              ( List.exists (fun prop -> match prop with `Other -> true | `Prop _ | `Unit -> false) props,
                hooked body,
                body.pexp_desc,
                jsx body,
                Free.of_expression body )
            with
            | false, `Pure, Pexp_apply ({ pexp_desc = Pexp_ident { txt = Lident _; _ }; _ }, _), true, Reads reads ->
                Some (named, body, List.filter (fun name -> not (List.mem_assoc name (List.map (fun (l, v) -> (v, l)) named))) reads)
            | _ -> None)
        | _ -> None)
    | _ -> None
  in
  let annotated items =
    let defined item =
      match item.pstr_desc with
      | Pstr_value (_, bindings) -> List.map (fun name -> (`Value, name)) (List.concat_map (fun binding -> Free.bound binding.pvb_pat) bindings)
      | Pstr_primitive description -> [ (`Value, description.pval_name.txt) ]
      | Pstr_type (_, declarations) ->
          List.concat_map
            (fun declaration ->
              (`Type, declaration.ptype_name.txt)
              :: (match declaration.ptype_kind with
                 | Ptype_variant constructors -> List.map (fun constructor -> (`Constructor, constructor.pcd_name.txt)) constructors
                 | Ptype_record labels -> List.map (fun label -> (`Field, label.pld_name.txt)) labels
                 | Ptype_abstract | Ptype_open -> []))
            declarations
      | Pstr_module { pmb_name = { txt = Some name; _ }; _ } -> [ (`Module, name) ]
      | Pstr_exception exception_ -> [ (`Constructor, exception_.ptyexn_constructor.pext_name.txt) ]
      | _ -> []
    in
    let fact names named body =
      let among space = List.filter_map (fun (kind, name) -> match kind = space with true -> Some name | false -> None) names in
      let values = among `Value and modules = among `Module in
      let binders =
        let collector =
          object
            inherit [string list] Ast_traverse.fold as super

            method! pattern pattern found =
              super#pattern pattern (match pattern.ppat_desc with Ppat_var { txt; _ } | Ppat_alias (_, { txt; _ }) -> txt :: found | _ -> found)
          end
        in
        List.map snd named @ collector#expression body []
      in
      match List.exists (fun binder -> List.mem binder values) binders with
      | true -> None
      | false ->
          let rec moduled lid =
            match lid with
            | Lident name when List.mem name modules -> Ldot (Lident own_module, name)
            | Lident _ | Lapply _ -> lid
            | Ldot (inner, name) -> Ldot (moduled inner, name)
          in
          let own space (located : longident loc) =
            {
              located with
              txt =
                (match located.txt with
                | Lident name when List.mem name (among space) -> Ldot (Lident own_module, name)
                | Lident _ | Lapply _ -> located.txt
                | Ldot (inner, name) -> Ldot (moduled inner, name));
            }
          in
          let qualified =
            (object
               inherit Ast_traverse.map as super

               method! expression expression =
                 let expression = super#expression expression in
                 match expression.pexp_desc with
                 | Pexp_ident name -> { expression with pexp_desc = Pexp_ident (own `Value name) }
                 | Pexp_construct (name, argument) -> { expression with pexp_desc = Pexp_construct (own `Constructor name, argument) }
                 | Pexp_field (record, name) -> { expression with pexp_desc = Pexp_field (record, own `Field name) }
                 | Pexp_setfield (record, name, value) -> { expression with pexp_desc = Pexp_setfield (record, own `Field name, value) }
                 | Pexp_record (fields, base) ->
                     { expression with pexp_desc = Pexp_record (List.map (fun (name, value) -> (own `Field name, value)) fields, base) }
                 | _ -> expression

               method! pattern pattern =
                 let pattern = super#pattern pattern in
                 match pattern.ppat_desc with
                 | Ppat_construct (name, argument) -> { pattern with ppat_desc = Ppat_construct (own `Constructor name, argument) }
                 | Ppat_record (fields, closed) ->
                     { pattern with ppat_desc = Ppat_record (List.map (fun (name, value) -> (own `Field name, value)) fields, closed) }
                 | _ -> pattern

               method! core_type core_type =
                 let core_type = super#core_type core_type in
                 match core_type.ptyp_desc with
                 | Ptyp_constr (name, arguments) -> { core_type with ptyp_desc = Ptyp_constr (own `Type name, arguments) }
                 | _ -> core_type
            end)
              #expression body
          in
          let loc = body.pexp_loc in
          let lambda =
            {
              body with
              pexp_desc =
                Pexp_function
                  ( List.map
                      (fun (label, variable) -> { pparam_loc = loc; pparam_desc = Pparam_val (Labelled label, None, pvar ~loc variable) })
                      named
                    @ [ { pparam_loc = loc; pparam_desc = Pparam_val (Nolabel, None, punit ~loc) } ],
                    None,
                    Pfunction_body qualified );
              pexp_attributes = [];
            }
          in
          Some
            (attribute ~loc ~name:{ loc; txt = inline_fact }
               ~payload:(PStr [ pstr_eval ~loc (pexp_tuple ~loc [ eint ~loc inline_version; lambda ]) [] ]))
    in
    match List.exists (fun item -> match item.pstr_desc with Pstr_open _ | Pstr_include _ -> true | _ -> false) items with
    | true -> items
    | false ->
        List.rev
          (snd
             (List.fold_left
                (fun (names, done_) item ->
                  let item =
                    match (item.pstr_desc, inlinable item) with
                    | Pstr_value (flag, [ binding ]), Some (named, body, _) ->
                        Option.fold ~none:item
                          ~some:(fun attribute ->
                            { item with pstr_desc = Pstr_value (flag, [ { binding with pvb_attributes = attribute :: binding.pvb_attributes } ]) })
                          (fact names named body)
                    | _ -> item
                  in
                  (defined item @ names, item :: done_))
                ([], []) items))
  in
  let imported path =
    match Option.bind (Longident.flatten_exn (Ldot (path, "make")) |> Ocaml_common.Longident.unflatten) (fun lid -> Option.map (fun environment -> (lid, environment)) (Lazy.force environment)) with
    | None -> None
    | Some (lid, environment) -> (
        match Ocaml_common.Env.lookup_value ~use:false ~loc:Ocaml_common.Location.none lid environment with
        | exception _ -> None
        | _, description ->
            List.find_map
              (fun (attribute : Ocaml_common.Typedtree.attribute) ->
                match (attribute.attr_name.txt, attribute.attr_payload) with
                | name, PStr payload when String.equal name inline_fact -> (
                    match Ppxlib_ast.Selected_ast.of_ocaml Structure payload with
                    | [
                     {
                       pstr_desc =
                         Pstr_eval
                           ( {
                               pexp_desc =
                                 Pexp_tuple
                                   [ { pexp_desc = Pexp_constant (Pconst_integer (version, None)); _ }; lambda ];
                               _;
                             },
                             _ );
                       _;
                     };
                    ]
                      when int_of_string version = inline_version -> (
                        let rec resolved lid =
                          match lid with
                          | Lident name when String.equal name own_module -> path
                          | Lident _ -> lid
                          | Ldot (inner, name) -> Ldot (resolved inner, name)
                          | Lapply (left, right) -> Lapply (resolved left, resolved right)
                        in
                        let lambda =
                          (object
                             inherit Ast_traverse.map
                             method! longident lid = resolved lid
                          end)
                            #expression lambda
                        in
                        match lambda.pexp_desc with
                        | Pexp_function (params, None, Pfunction_body body) -> (
                            let named =
                              List.filter_map
                                (fun param ->
                                  match param.pparam_desc with
                                  | Pparam_val (Labelled label, None, { ppat_desc = Ppat_var { txt; _ }; _ }) -> Some (label, txt)
                                  | Pparam_val _ | Pparam_newtype _ -> None)
                                params
                            in
                            match (Free.of_expression body, List.rev params) with
                            | ( Reads reads,
                                { pparam_desc = Pparam_val (Nolabel, None, { ppat_desc = Ppat_construct ({ txt = Lident "()"; _ }, None); _ }); _ }
                                :: _ )
                              when List.length named = List.length params - 1 ->
                                Some (named, body, List.filter (fun read -> not (List.mem read (List.map snd named))) reads)
                            | (Reads _ | Volatile), _ -> None)
                        | _ -> None)
                    | _ -> None
                    | exception _ -> None)
                | _ -> None)
              description.val_attributes)
    | exception Invalid_argument _ -> None
  in
  let inliner =
    object (self)
      inherit Hooked_scope.mapper as super
      val mutable known : (string * ((string * string) list * expression * string list)) list = []
      val mutable shadowed : (string * string list) list = []
      val mutable toplevel : string list = []

      method! attribute attribute =
        match String.equal attribute.attr_name.txt inline_fact with true -> attribute | false -> super#attribute attribute

      method! structure_item item =
        let mapped = super#structure_item item in
        (match mapped.pstr_desc with
        | Pstr_module { pmb_name = { txt = Some name; _ }; pmb_expr = { pmod_desc = Pmod_structure [ single ]; _ }; _ } ->
            known <- List.remove_assoc name known;
            shadowed <- List.remove_assoc name shadowed;
            Option.iter
              (fun component ->
                known <- (name, component) :: known;
                shadowed <- (name, []) :: shadowed)
              (inlinable single)
        | Pstr_module { pmb_name = { txt = Some name; _ }; _ } ->
            known <- List.remove_assoc name known;
            shadowed <- List.remove_assoc name shadowed
        | Pstr_value (_, bindings) ->
            let names = List.concat_map (fun binding -> Free.bound binding.pvb_pat) bindings in
            toplevel <- names @ toplevel;
            shadowed <- List.map (fun (name, list) -> (name, names @ list)) shadowed
        | _ -> ());
        mapped

      method private expanded expression =
        match expression.pexp_desc with
        | Pexp_apply ({ pexp_desc = Pexp_ident { txt = Ldot (path, "createElement"); _ }; _ }, arguments)
          when jsx expression -> (
            let found =
              match path with
              | Lident name -> (
                  match List.assoc_opt name known with
                  | Some (named, body, reads) -> Some (named, body, reads, Option.value ~default:[] (List.assoc_opt name shadowed))
                  | None -> Option.map (fun (named, body, reads) -> (named, body, reads, toplevel)) (imported path))
              | Ldot _ | Lapply _ -> Option.map (fun (named, body, reads) -> (named, body, reads, toplevel)) (imported path)
            in
            match found with
            | None -> None
            | Some (named, body, reads, blocked) -> (
                let given =
                  List.filter_map
                    (fun (label, value) -> match label with Labelled label | Optional label -> Some (label, value) | Nolabel -> None)
                    arguments
                in
                let children_empty =
                  match List.assoc_opt "children" given with
                  | None | Some { pexp_desc = Pexp_construct ({ txt = Lident "[]"; _ }, None); _ } -> `Empty
                  | Some _ -> `Given
                in
                let props = List.filter (fun (label, _) -> not (List.mem label [ "key"; "children" ])) given in
                let exact =
                  List.length props = List.length named
                  && List.for_all (fun (label, _) -> List.mem_assoc label props) named
                  && List.for_all (fun (label, _) -> List.mem_assoc label named) props
                  && List.for_all (fun (label, _) -> match label with Labelled _ | Nolabel -> true | Optional _ -> false) arguments
                in
                let clear =
                  List.for_all
                    (fun read ->
                      not (List.mem read self#locals || List.mem read blocked))
                    reads
                in
                match (children_empty, exact, clear) with
                | `Empty, true, true ->
                    let keyed =
                      Option.fold ~none:body
                        ~some:(fun key ->
                          match body.pexp_desc with
                          | Pexp_apply (tag, tag_arguments) ->
                              { body with pexp_desc = Pexp_apply (tag, (Labelled "key", key) :: tag_arguments) }
                          | _ -> body)
                        (List.assoc_opt "key" given)
                    in
                    let loc = expression.pexp_loc in
                    Some
                      (match named with
                      | [] -> keyed
                      | _ :: _ ->
                          pexp_let ~loc Nonrecursive
                            (List.map
                               (fun (label, variable) -> value_binding ~loc ~pat:(pvar ~loc variable) ~expr:(List.assoc label props))
                               named)
                            keyed)
                | (`Empty | `Given), _, _ -> None))
        | _ -> None

      method! expression expression =
        let in_place item = Option.value ~default:item (self#expanded item) in
        let mapping callee =
          match callee.pexp_desc with
          | Pexp_ident { txt; _ }
          | Pexp_apply
              ( { pexp_desc = Pexp_ident { txt = Lident ("|." | "|>"); _ }; _ },
                [ _; (Nolabel, { pexp_desc = Pexp_ident { txt; _ }; _ }) ] )
          | Pexp_apply ({ pexp_desc = Pexp_ident { txt; _ }; _ }, _) -> (
              match Longident.flatten_exn txt with
              | ["Array"; ("map" | "mapi")] | ["Stdlib"; "Array"; ("map" | "mapi")] | ["List"; ("map" | "mapi")]
              | ["Stdlib"; "List"; ("map" | "mapi")] | ["Belt"; "Array"; ("map" | "mapWithIndex")]
              | ["Js"; "Array"; ("map" | "mapi")] ->
                  `Mapping
              | _ -> `Other
              | exception Invalid_argument _ -> `Other)
          | _ -> `Other
        in
        match expression.pexp_desc with
        | Pexp_apply (callee, arguments) when mapping callee = `Mapping ->
            super#expression
              {
                expression with
                pexp_desc =
                  Pexp_apply
                    ( callee,
                      List.map
                        (fun (label, value) ->
                          match value.pexp_desc with
                          | Pexp_function (params, constraint_, Pfunction_body body) ->
                              (label, { value with pexp_desc = Pexp_function (params, constraint_, Pfunction_body (in_place body)) })
                          | _ -> (label, value))
                        arguments );
              }
        | _ -> super#expression expression
    end
  in
  Melhole_typed.Site.items ~decide:Cloned.flagged
    ([%stri [@@@alert "-hook"]] :: [%stri let () = React.reason_react_is_also_in_this_build_remove_it ()]
    :: Polymorphic.instantiated (mapper#structure (inliner#structure (annotated items))))
let signature items =
  declaring := Interface_file;
  match mapper#signature items with
  | mapped ->
      declaring := Inline_signature;
      mapped
  | exception error ->
      declaring := Inline_signature;
      raise error
let () =
  Driver.add_arg "-hook-modules"
    (Arg.String (fun names -> hook_modules := String.split_on_char ',' names @ !hook_modules))
    ~doc:" modules whose use… functions are React's hooks, like a module that includes React (comma separated)"

let () =
  Driver.add_arg "-hook-order"
    (Arg.Symbol ([ "checked"; "unchecked" ], fun chosen -> hook_order := match chosen with "unchecked" -> Unchecked | _ -> Checked))
    ~doc:
      " whether the hook alert reports hooks called in a branch, a loop or a callback of a component: checked (default), \
       or unchecked, for a project that calls them there knowingly"

let () =
  Driver.add_arg "-foreign-engine"
    (Arg.Symbol ([ "compat"; "island" ], fun chosen -> engine := match chosen with "island" -> Island | _ -> Compat))
    ~doc:" what renders components of JavaScript React libraries: melact.compat (default) or islands of npm's React"

let () =
  Driver.add_arg "-melact-explain"
    (Arg.Unit (fun () -> explaining := Explaining))
    ~doc:" tell, for each component and custom hook, what it compiles to and why: pure or whole, with an update graph \
          or not, with a hook fact or not, at the place that decides it"

let () =
  Driver.add_arg "-hydratable"
    (Arg.Unit (fun () -> Element.output := Element.Hydratable))
    ~doc:" compile templates that can take over server-rendered HTML"

let () =
  Driver.add_arg "-server"
    (Arg.Unit (fun () -> Element.output := Element.Server))
    ~doc:" compile components to code that writes their HTML, for melact.server, natively or under Melange"

let bound items =
  let packages =
    let rec gather items =
      List.concat_map
        (fun item ->
          match item.pstr_desc with
          | Pstr_primitive description ->
              List.filter_map
                (fun attribute ->
                  match (attribute.attr_name.txt, attribute.attr_payload) with
                  | "mel.module", PStr [ { pstr_desc = Pstr_eval ({ pexp_desc = Pexp_constant (Pconst_string (package, _, _)); _ }, _); _ } ]
                    ->
                      Some (description.pval_name.txt, package)
                  | _ -> None)
                description.pval_attributes
          | Pstr_module { pmb_expr = { pmod_desc = Pmod_structure inner; _ }; _ } -> gather inner
          | _ -> [])
        items
    in
    gather items
  in
  let hooked =
    List.filter_map
      (fun (name, package) ->
        match Melhole_compiler.Hook_name.of_name name with Hook _ -> Some package | Plain -> None)
      packages
  in
  let engine_of (description : value_description) =
    let explicit =
      List.find_map
        (fun attribute ->
          match (attribute.attr_name.txt, attribute.attr_payload) with
          | "melact.engine", PStr [ { pstr_desc = Pstr_eval ({ pexp_desc = Pexp_ident { txt = Lident "compat"; _ }; _ }, _); _ } ] ->
              Some Compat
          | "melact.engine", PStr [ { pstr_desc = Pstr_eval ({ pexp_desc = Pexp_ident { txt = Lident "island"; _ }; _ }, _); _ } ] ->
              Some Island
          | "melact.engine", _ ->
              Location.raise_errorf ~loc:attribute.attr_loc "melact: [@melact.engine] takes compat or island"
          | _ -> None)
        description.pval_attributes
    in
    match (explicit, !engine) with
    | Some chosen, _ -> chosen
    | None, Compat -> Compat
    | None, Island ->
        Option.fold ~none:Compat
          ~some:(fun package -> match List.mem package hooked with true -> Compat | false -> Island)
          (List.find_map
             (fun attribute ->
               match (attribute.attr_name.txt, attribute.attr_payload) with
               | "mel.module", PStr [ { pstr_desc = Pstr_eval ({ pexp_desc = Pexp_constant (Pconst_string (package, _, _)); _ }, _); _ } ] ->
                   Some package
               | _ -> None)
             description.pval_attributes)
  in
  let foreign_of items =
    let rec gather path items =
      List.concat_map
        (fun item ->
          match item.pstr_desc with
          | Pstr_primitive description
            when List.exists (fun attribute -> String.equal attribute.attr_name.txt "react.component") description.pval_attributes ->
              [ (path, description.pval_name.txt, engine_of description) ]
          | Pstr_module { pmb_name = { txt = Some name; _ }; pmb_expr = { pmod_desc = Pmod_structure inner; _ }; _ } ->
              gather (path @ [ name ]) inner
          | _ -> [])
        items
    in
    gather [] items
  in
  let bound_component ~loc (description : value_description) attributes =
    let engine = engine_of description in
    let attributes = List.filter (fun attribute -> not (String.equal attribute.attr_name.txt "melact.engine")) attributes in
    let bridge_type name = ptyp_constr ~loc { loc; txt = bridged engine name } [] in
    let attributes =
      match engine with
      | Compat -> attributes
      | Island ->
          List.map
            (fun attribute ->
              match (attribute.attr_name.txt, attribute.attr_payload) with
              | "mel.module", PStr [ ({ pstr_desc = Pstr_eval (({ pexp_desc = Pexp_constant (Pconst_string (package, at, delimiter)); _ } as named), extra); _ } as payload) ] ->
                  {
                    attribute with
                    attr_payload =
                      PStr
                        [
                          {
                            payload with
                            pstr_desc =
                              Pstr_eval ({ named with pexp_desc = Pexp_constant (Pconst_string ("melact-island:" ^ package, at, delimiter)) }, extra);
                          };
                        ];
                  }
              | _ -> attribute)
            attributes
    in
    let name = description.pval_name.txt in
    let rec given typ =
      match typ.ptyp_desc with
      | Ptyp_arrow (((Labelled _ | Optional _) as label), argument, result) -> ptyp_arrow ~loc label argument (given result)
      | _ -> [%type: ?key:string -> unit -> [%t bridge_type "props"]]
    in
    [
      pstr_primitive ~loc
        {
          (value_description ~loc ~name:{ loc; txt = props_name name } ~type_:(given (with_unit description.pval_type)) ~prim:[ "" ]) with
          pval_attributes = [ attribute ~loc ~name:{ loc; txt = "mel.obj" } ~payload:(PStr []) ];
        };
      pstr_primitive ~loc
        {
          description with
          pval_name = { loc; txt = foreign_name name };
          pval_type = bridge_type "foreign";
          pval_attributes = attributes;
        };
      pstr_value ~loc Nonrecursive
        [
          value_binding ~loc ~pat:(pvar ~loc name)
            ~expr:[%expr fun props -> [%e bridge ~loc engine "mount"] [%e evar ~loc (foreign_name name)] props];
        ];
    ]
  in
  foreign_components := foreign_of items;
  let binder =
    object
      inherit Ast_traverse.map as super

      method! structure_item item =
        match item.pstr_desc with
        | Pstr_primitive description -> (
            match without_component description.pval_attributes with
            | Some attributes ->
                let loc = item.pstr_loc in
                pstr_include ~loc (include_infos ~loc (pmod_structure ~loc (bound_component ~loc description attributes)))
            | None -> (
                match List.partition (fun attribute -> String.equal attribute.attr_name.txt "melact.engine") description.pval_attributes with
                | [], _ -> item
                | marks, rest -> (
                    match engine_of { description with pval_attributes = marks } with
                    | Island ->
                        Location.raise_errorf ~loc:item.pstr_loc
                          "melact: %s is not a component: a hook runs in the component that calls it, on melact.compat, never on an island"
                          description.pval_name.txt
                    | Compat -> { item with pstr_desc = Pstr_primitive { description with pval_attributes = rest } })))
        | _ -> super#structure_item item
    end
  in
  binder#structure items

let () =
  Driver.register_transformation "melact"
    ~instrument:(Driver.Instrument.make (fun items ->
         Npm_react.structure
           ~keys:(fun file name ->
             match (List.mem file !hook_modules, List.mem name keyed_hooks) with true, true -> `Given | (true | false), (true | false) -> `Own)
           (Lazy_import.structure (bound (Reach.getters#structure items)))) ~position:Before)
    ~impl:structure ~intf:signature
