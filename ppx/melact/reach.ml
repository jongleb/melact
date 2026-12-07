open Ocaml_common

type source = Given of int | Items of int | Read of int | Given_result | Unknown | Null | Listed
type target = Into of int | Into_result | Into_clone
type flow = { source : source; target : target }

type t = {
  labels : (Ppxlib.Location.t * string list) list;
  literals : Ppxlib.Location.t list;
  plain : Ppxlib.Location.t list;
  reported : Ppxlib.Location.t list;
  accepted : Ppxlib.Location.t list;
  packed : Ppxlib.Location.t list;
  facts : (Ppxlib.Location.t * flow list) list;
}

let name = "melact.flows"

let of_attributes (attributes : Typedtree.attributes) =
  let open Ppxlib in
  let word (expression : expression) =
    match expression.pexp_desc with
    | Pexp_constant (Pconst_integer (at, None)) -> Option.map (fun at -> `Position at) (int_of_string_opt at)
    | Pexp_ident { txt = Lident word; _ } -> Some (`Word word)
    | Pexp_apply
        ( { pexp_desc = Pexp_ident { txt = Lident "items"; _ }; _ },
          [ (Nolabel, { pexp_desc = Pexp_constant (Pconst_integer (at, None)); _ }) ] ) ->
        Option.map (fun at -> `Contained at) (int_of_string_opt at)
    | Pexp_apply
        ( { pexp_desc = Pexp_ident { txt = Lident "read"; _ }; _ },
          [ (Nolabel, { pexp_desc = Pexp_constant (Pconst_integer (at, None)); _ }) ] ) ->
        Option.map (fun at -> `Read at) (int_of_string_opt at)
    | _ -> None
  in
  let flow (item : expression) =
    match item.pexp_desc with
    | Pexp_tuple [ from; into ] -> (
        match
          ( (match word from with
            | Some (`Position at) -> Some (Given at)
            | Some (`Contained at) -> Some (Items at)
            | Some (`Read at) -> Some (Read at)
            | Some (`Word "result") -> Some Given_result
            | Some (`Word "unknown") -> Some Unknown
            | Some (`Word "null") -> Some Null
            | Some (`Word "list") -> Some Listed
            | Some (`Word _) | None -> None),
            match word into with
            | Some (`Position at) -> Some (Into at)
            | Some (`Word "result") -> Some Into_result
            | Some (`Word "clone") -> Some Into_clone
            | Some (`Word _ | `Contained _ | `Read _) | None -> None )
        with
        | Some source, Some target -> Some { source; target }
        | (Some _ | None), (Some _ | None) -> None)
    | _ -> None
  in
  let rec flows (expression : expression) =
    match expression.pexp_desc with
    | Pexp_construct ({ txt = Lident "[]"; _ }, None) -> Some []
    | Pexp_construct ({ txt = Lident "::"; _ }, Some { pexp_desc = Pexp_tuple [ item; rest ]; _ }) ->
        Option.bind (flow item) (fun found -> Option.map (List.cons found) (flows rest))
    | _ -> None
  in
  List.find_map
    (fun (attribute : Ocaml_common.Typedtree.attribute) ->
      match (attribute.attr_name.txt, attribute.attr_payload) with
      | found, PStr payload when String.equal found name -> (
          match Ppxlib_ast.Selected_ast.of_ocaml Structure payload with
          | [ { pstr_desc = Pstr_eval (listed, _); _ } ] -> flows listed
          | _ -> None
          | exception _ -> None)
      | _ -> None)
    attributes

let fact ~loc flows =
  let open Ppxlib in
  let open Ast_builder.Default in
  attribute ~loc ~name:{ loc; txt = name }
    ~payload:
      (PStr
         [
           pstr_eval ~loc
             (elist ~loc
                (List.map
                   (fun { source; target } ->
                     pexp_tuple ~loc
                       [
                         (match source with
                         | Given at -> eint ~loc at
                         | Items at -> eapply ~loc (evar ~loc "items") [ eint ~loc at ]
                         | Read at -> eapply ~loc (evar ~loc "read") [ eint ~loc at ]
                         | Given_result -> evar ~loc "result"
                         | Unknown -> evar ~loc "unknown"
                         | Null -> evar ~loc "null"
                         | Listed -> evar ~loc "list");
                         (match target with
                         | Into at -> eint ~loc at
                         | Into_result -> evar ~loc "result"
                         | Into_clone -> evar ~loc "clone");
                       ])
                   flows))
             [];
         ])

let getter = "melact.get"

let getters =
  let open Ppxlib in
  object
    inherit Ast_traverse.map

    method! value_description description =
      let marked name = List.find_opt (fun (attribute : attribute) -> String.equal attribute.attr_name.txt name) description.pval_attributes in
      let named (expression : expression) =
        match expression.pexp_desc with Pexp_constant (Pconst_string (name, _, _)) -> Some name | _ -> None
      in
      let scopes =
        match marked "mel.scope" with
        | None -> Some []
        | Some { attr_payload = PStr [ { pstr_desc = Pstr_eval ({ pexp_desc = Pexp_tuple items; _ }, _); _ } ]; _ } ->
            List.fold_right
              (fun item found -> Option.bind found (fun found -> Option.map (fun name -> name :: found) (named item)))
              items (Some [])
        | Some { attr_payload = PStr [ { pstr_desc = Pstr_eval (scope, _); _ } ]; _ } -> Option.map (fun name -> [ name ]) (named scope)
        | Some _ -> None
      in
      match (marked "mel.get", description.pval_prim, scopes) with
      | Some _, [ field ], Some scopes ->
          let loc = description.pval_loc in
          let open Ast_builder.Default in
          {
            description with
            pval_attributes =
              attribute ~loc ~name:{ loc; txt = getter }
                ~payload:(PStr [ pstr_eval ~loc (elist ~loc (List.map (estring ~loc) (scopes @ [ field ]))) [] ])
              :: description.pval_attributes;
          }
      | (Some _ | None), _, _ -> description
  end

let value_name env path =
  List.fold_left
    (fun name (packed, plain) ->
      match String.starts_with ~prefix:packed name with
      | true -> plain ^ String.sub name (String.length packed) (String.length name - String.length packed)
      | false -> name)
    (match Env.normalize_value_path None env path with exception _ -> Path.name path | normal -> Path.name normal)
    [ ("Stdlib__", "Stdlib."); ("Belt__Belt_", "Belt_"); ("Js__Js_", "Js_"); ("Melact_runtime__", "Melact_runtime.") ]

let items (expression : Typedtree.expression) =
  match expression.exp_desc with
  | Typedtree.Texp_array (_, items) -> items
  | Typedtree.Texp_apply
      ({ exp_desc = Typedtree.Texp_ident (_, _, description); _ }, [ (_, Typedtree.Arg { exp_desc = Typedtree.Texp_array (_, items); _ }) ])
    when List.for_all
           (fun flow -> List.mem flow (Option.value ~default:[] (of_attributes description.val_attributes)))
           [ { source = Given 0; target = Into_result }; { source = Listed; target = Into_result } ] ->
      items
  | _ -> [ expression ]

(** What a value of a type can do with elements, from the least to the most. *)
type shape =
  | Inert  (** It holds none. *)
  | Readable  (** It holds some, and nothing can be put into it: an element, a list or a variant of them. *)
  | Called  (** It is or holds a function, which elements can be given to and come out of. *)
  | Stored  (** Elements can be put into it and read back: an array, a mutable field, a type it cannot see inside. *)

let joined one other =
  match (one, other) with
  | Stored, (Inert | Readable | Called | Stored) | (Inert | Readable | Called), Stored -> Stored
  | Called, (Inert | Readable | Called) | (Inert | Readable), Called -> Called
  | Readable, (Inert | Readable) | Inert, Readable -> Readable
  | Inert, Inert -> Inert

(** What the shape of a type being computed depends on: a type node, an abbreviation applied to these type nodes or a
    type declaration still being computed. An abbreviation is followed by its path, as each expansion of a recursive one
    may copy its body anew, so that no node of it is seen twice. *)
type visit = Node of int | Expanded of Path.t * int list | Declared of Types.Uid.t

(** The shape of a type where a type variable has the shape [variables]. A type that holds itself counts once: the
    shape of a cycle is the join of what it holds besides itself. *)
let shape =
  let nodes = Hashtbl.create 256 and declarations = Hashtbl.create 64 in
  fun ~variables env type_expr ->
    let joined_all = List.fold_left (fun (found, cuts) (shape, more) -> (joined found shape, cuts @ more)) (Inert, []) in
    let rec shaped visiting type_expr =
      let head = Ctype.expand_head_opt env type_expr in
      let key = Node (Types.get_id head) in
      let expanded =
        match Types.get_desc type_expr with
        | Types.Tconstr (path, arguments, _) when not (Types.eq_type type_expr head) ->
            Some (Expanded (path, List.map Types.get_id arguments))
        | _ -> None
      in
      match (Hashtbl.find_opt nodes (variables, Types.get_id head), expanded) with
      | Some found, _ -> (found, [])
      | None, _ when List.mem key visiting -> (Inert, [ key ])
      | None, Some again when List.mem again visiting -> (Inert, [ again ])
      | None, (Some _ | None) ->
          let entered = key :: Option.to_list expanded in
          let found, cuts = described (entered @ visiting) head in
          let cuts = List.filter (fun cut -> not (List.mem cut entered)) cuts in
          (match cuts with [] -> Hashtbl.replace nodes (variables, Types.get_id head) found | _ :: _ -> ());
          (found, cuts)
    and described visiting head =
      match Types.get_desc head with
      | Types.Tvar _ | Types.Tunivar _ -> (variables, [])
      | Types.Tarrow (_, parameter, result, _) -> (
          match joined_all [ shaped visiting parameter; shaped visiting result ] with
          | Inert, cuts -> (Inert, cuts)
          | (Readable | Called | Stored), cuts -> (Called, cuts))
      | Types.Ttuple items -> joined_all (List.map (fun (_, item) -> shaped visiting item) items)
      | Types.Tpoly (inner, _) -> shaped visiting inner
      | Types.Tvariant row ->
          joined_all
            (((match Types.row_closed row with true -> Inert | false -> variables), [])
            :: List.concat_map
                 (fun (_, field) ->
                   match Types.row_field_repr field with
                   | Types.Rpresent None | Types.Rabsent -> []
                   | Types.Rpresent (Some held) -> [ shaped visiting held ]
                   | Types.Reither (_, held, _) -> List.map (shaped visiting) held)
                 (Types.row_fields row))
      | Types.Tconstr (path, arguments, _) -> named visiting path arguments
      | Types.Tobject _ | Types.Tpackage _ | Types.Tfunctor _ -> (Stored, [])
      | Types.Tfield _ | Types.Tnil | Types.Tlink _ | Types.Tsubst _ -> (Inert, [])
    and named visiting path arguments =
      let given = List.map (shaped visiting) arguments in
      let all = joined_all given in
      match
        ( Melhole_typed.Answer.name env path,
          List.find_opt (Path.same path)
            [
              Predef.path_int; Predef.path_char; Predef.path_string; Predef.path_bytes; Predef.path_float; Predef.path_bool;
              Predef.path_unit; Predef.path_exn; Predef.path_nativeint; Predef.path_int32; Predef.path_int64;
              Predef.path_extension_constructor; Predef.path_floatarray;
            ],
          List.find_opt (Path.same path) [ Predef.path_list; Predef.path_option; Predef.path_lazy_t; Predef.path_iarray ] )
      with
      | "React.element", _, _ -> (Readable, [])
      | _, Some _, _ -> (Inert, [])
      | _, None, Some _ -> all
      | _, None, None when Path.same path Predef.path_array -> (
          match all with Inert, cuts -> (Inert, cuts) | (Readable | Called | Stored), cuts -> (Stored, cuts))
      | _, None, None -> (
          match Env.find_type path env with
          | exception Not_found -> (Stored, [])
          | declaration -> (
              let key = Declared declaration.type_uid and memo = (variables, declaration.type_uid, List.map fst given) in
              match Hashtbl.find_opt declarations memo with
              | Some found -> (found, [])
              | None when List.mem key visiting -> (Inert, [ key ])
              | None ->
                  let visiting = key :: visiting in
                  let applied type_expr =
                    match Ctype.apply env declaration.type_params type_expr arguments with
                    | exception Ctype.Cannot_apply -> (Stored, [])
                    | instance -> shaped visiting instance
                  in
                  let fields labels =
                    List.map
                      (fun (field : Types.label_declaration) ->
                        match (field.ld_mutable, applied field.ld_type) with
                        | _, (Inert, cuts) -> (Inert, cuts)
                        | Asttypes.Mutable, ((Readable | Called | Stored), cuts) -> (Stored, cuts)
                        | Asttypes.Immutable, found -> found)
                      labels
                  in
                  let found, cuts =
                    match declaration.type_kind with
                    | Types.Type_abstract _ | Types.Type_external _ | Types.Type_open -> (Stored, [])
                    | Types.Type_record (labels, _) -> joined_all (fields labels)
                    | Types.Type_variant (constructors, _) ->
                        joined_all
                          (List.concat_map
                             (fun (constructor : Types.constructor_declaration) ->
                               match constructor.cd_args with
                               | Types.Cstr_tuple items -> List.map applied items
                               | Types.Cstr_record labels -> fields labels)
                             constructors)
                  in
                  let cuts = List.filter (fun cut -> cut <> key) cuts in
                  (match cuts with [] -> Hashtbl.replace declarations memo found | _ :: _ -> ());
                  (found, cuts)))
    in
    fst (shaped [] type_expr)

(** Who moves an element across an occurrence of a type in a function's type: the caller into the function, the
    function out to its caller, or both. *)
type direction = Read | Written | Both

(** What an occurrence holds: a type variable of the function's type, or elements of a type it names. *)
type part = Variable of int | Concrete

let occurrences env direction type_expr =
  let flipped direction = match direction with Read -> Written | Written -> Read | Both -> Both in
  let rec walk direction type_expr found =
    let head = Ctype.expand_head_opt env type_expr in
    let everywhere () =
      List.map (fun variable -> (Variable (Types.get_id variable), Both)) (Ctype.free_variables ~env head)
      @
      match shape ~variables:Inert env head with
      | Inert -> found
      | Readable | Called | Stored -> (Concrete, Both) :: found
    in
    match Types.get_desc head with
    | Types.Tvar _ | Types.Tunivar _ -> (Variable (Types.get_id head), direction) :: found
    | Types.Tarrow (_, parameter, result, _) -> walk (flipped direction) parameter (walk direction result found)
    | Types.Ttuple items -> List.fold_left (fun found (_, item) -> walk direction item found) found items
    | Types.Tpoly (inner, _) -> walk direction inner found
    | Types.Tconstr (path, arguments, _) -> (
        let found =
          match shape ~variables:Inert env head with
          | Inert -> found
          | Readable -> (Concrete, direction) :: found
          | Called | Stored -> (Concrete, Both) :: found
        in
        let variances = match Env.find_type path env with exception Not_found -> [] | declaration -> declaration.type_variance in
        match List.length variances = List.length arguments with
        | true ->
            List.fold_left2
              (fun found argument variance ->
                match Types.Variance.get_upper variance with
                | true, false -> walk direction argument found
                | false, true -> walk (flipped direction) argument found
                | true, true -> walk Both argument found
                | false, false -> found)
              found arguments variances
        | false -> List.fold_left (fun found argument -> walk Both argument found) found arguments)
    | Types.Tvariant _ | Types.Tobject _ | Types.Tpackage _ | Types.Tfunctor _ -> everywhere ()
    | Types.Tfield _ | Types.Tnil | Types.Tlink _ | Types.Tsubst _ -> found
  in
  walk direction type_expr []

(** Where a function's type lets it move elements: positions 0 to n - 1 are its parameters. *)
type position = Parameter of int | Result

let scheme env scheme ~instance =
  let rec split at type_expr =
    match Types.get_desc (Ctype.expand_head_opt env type_expr) with
    | Types.Tarrow (_, parameter, result, _) ->
        let parameters, last = split (at + 1) result in
        ((Parameter at, parameter) :: parameters, last)
    | Types.Tpoly (inner, []) -> split at inner
    | _ -> ([], type_expr)
  in
  let parameters, result = split 0 scheme in
  let found =
    List.concat_map
      (fun (position, type_expr) ->
        List.map
          (fun (part, direction) -> (position, part, direction))
          (occurrences env (match position with Parameter _ -> Read | Result -> Written) type_expr))
      ((Result, result) :: parameters)
  in
  (* What each type variable stands for at this call, where the arguments' types show it. *)
  let instances =
    let rec matched general particular found =
      let general = Ctype.expand_head_opt env general and particular = Ctype.expand_head_opt env particular in
      match (Types.get_desc general, Types.get_desc particular) with
      | (Types.Tvar _ | Types.Tunivar _), _ -> (Variable (Types.get_id general), particular) :: found
      | Types.Tarrow (_, parameter, result, _), Types.Tarrow (_, given, returned, _) -> matched parameter given (matched result returned found)
      | Types.Ttuple items, Types.Ttuple given when List.length items = List.length given ->
          List.fold_left2 (fun found (_, item) (_, given) -> matched item given found) found items given
      | Types.Tconstr (path, arguments, _), Types.Tconstr (other, given, _)
        when Path.same path other && List.length arguments = List.length given ->
          List.fold_left2 (fun found argument given -> matched argument given found) found arguments given
      | Types.Tpoly (inner, _), _ -> matched inner particular found
      | _ -> found
    in
    List.fold_left
      (fun found (position, type_expr) ->
        Option.fold ~none:found ~some:(fun particular -> matched type_expr particular found) (instance position))
      [] ((Result, result) :: parameters)
  in
  let storing part =
    List.exists (fun (other, particular) -> other = part && shape ~variables:Readable env particular = Stored) instances
  in
  let where part kind =
    List.sort_uniq compare
      (List.filter_map
         (fun (position, other, direction) ->
           match (other = part, kind, direction) with
           | true, `Read, (Read | Both) | true, `Written, (Written | Both) -> Some position
           | true, `Read, Written | true, `Written, Read | false, (`Read | `Written), (Read | Written | Both) -> None)
         found)
  in
  let readable =
    List.sort_uniq compare
      (List.filter_map
         (fun (position, _, direction) -> match direction with Read | Both -> Some position | Written -> None)
         found)
  in
  let entering position = match position with Parameter at -> Given at | Result -> Given_result in
  let leaving position = match position with Parameter at -> Into at | Result -> Into_result in
  let between sources targets =
    List.concat_map (fun target -> List.map (fun source -> { source; target = leaving target }) sources) targets
  in
  let parts = List.sort_uniq compare (List.map (fun (_, part, _) -> part) found) in
  ( List.length parameters,
    List.sort_uniq compare
      (List.concat_map
         (fun part ->
           let reads = where part `Read and writes = where part `Written in
           match (part, reads, writes) with
           | _, _, [] -> []
           | Variable _, _ :: _, _ :: _ -> (
               between (List.map entering reads) writes
               @
               (* A value that stores elements is the same value where the function hands it: what is put into it
                  there, by the caller into the result or by a function it is given, is put into it where it came from. *)
               match storing part with
               | false -> []
               | true ->
                   let handed =
                     List.filter
                       (fun position ->
                         match position with
                         | Result -> true
                         | Parameter _ ->
                             List.exists
                               (fun (other, held, direction) ->
                                 match (other = position && held = part, direction) with
                                 | true, Written -> true
                                 | true, (Read | Both) | false, (Read | Written | Both) -> false)
                               found)
                       writes
                   in
                   between (List.map entering handed) (List.filter (fun read -> not (List.mem read writes)) reads))
           | Variable _, [], _ :: _ | Concrete, _, _ :: _ -> between (Unknown :: List.map entering readable) writes)
         parts) )

(** Where an element that may reach a node comes from. *)
type origin =
  | Entered of source
  | Label of string  (** The elements a component is given as this label. *)
  | Literal of Ppxlib.Location.t  (** The JSX literal at this location, compiled clonable. *)
  | Cloned  (** A clone's result, which can be cloned again. *)

module Origins = Set.Make (struct
  type t = origin

  let compare = compare
end)

type graph = {
  mutable size : int;
  edges : (int, int) Hashtbl.t;
  read_out : (int, int) Hashtbl.t;
      (** [into] holds the elements read out of those [from] holds, as [React.Children] reads them: a list is read
          through, so what [from] holds reaches [into] but the list itself, and an argument's elements reach it as
          what is read out of that argument. *)
  contents : (int, int) Hashtbl.t;
      (** [into] holds the elements contained in the elements [from] holds: what [props.children] reads there. *)
  bodies : (Ppxlib.Location.t, int) Hashtbl.t;  (** What the [make] of each JSX literal compiled clonable builds. *)
  seeds : (int, origin) Hashtbl.t;
}

(** What is put into a value: what it is given and, for a function it is or holds, what that function puts into what
    it is given, which comes out of it only into those values, never among the elements it returns. *)
type put = { given : int; written : int }

(** The nodes of a value: what can be read from it and, when anything can be put into it, what is put. *)
type pair = { held : int; put : put option }

(** What a node of the graph reaches. *)
type sink =
  | Clone_site of Ppxlib.Location.t
  | Given_to_label of Ppxlib.Location.t
      (** An element given to a label a component clones, which the exact trace could not see. *)
  | Given_to_clone of Ppxlib.Location.t  (** A value given to a function that clones its elements, reported at this location. *)

let node graph =
  graph.size <- graph.size + 1;
  graph.size

let edge graph from into = Hashtbl.add graph.edges from into

(** A new node that holds the elements contained in those [from] holds. *)
let contained graph from =
  let inner = node graph in
  Hashtbl.add graph.contents from inner;
  inner

(** A new node that holds the elements read out of those [from] holds. *)
let read graph from =
  let inner = node graph in
  Hashtbl.add graph.read_out from inner;
  inner

let seed graph at origin = Hashtbl.add graph.seeds at origin

let pair graph shape =
  match shape with
  | Inert -> None
  | Readable -> Some { held = node graph; put = None }
  | Called -> Some { held = node graph; put = Some { given = node graph; written = node graph } }
  | Stored ->
      let held = node graph and given = node graph in
      edge graph given held;
      Some { held; put = Some { given; written = node graph } }

let typed graph env type_expr = pair graph (shape ~variables:Readable env type_expr)

(** [from] becomes [into]: [into] holds what [from] holds and writes what it writes, and what is put into [into] is
    put into [from]. *)
let becomes graph from into =
  match (from, into) with
  | Some from, Some into -> (
      edge graph from.held into.held;
      match (from.put, into.put) with
      | Some source, Some target ->
          edge graph target.given source.given;
          edge graph source.written target.written
      | (Some _ | None), (Some _ | None) -> ())
  | (Some _ | None), (Some _ | None) -> ()

let propagated graph fragments =
  let origins = Hashtbl.create 64 and queue = Queue.create () in
  let add at more =
    let known = Option.value ~default:Origins.empty (Hashtbl.find_opt origins at) in
    match Origins.subset more known with
    | true -> ()
    | false ->
        Hashtbl.replace origins at (Origins.union known more);
        Queue.add at queue
  in
  let held at = Option.value ~default:Origins.empty (Hashtbl.find_opt origins at) in
  Hashtbl.iter (fun at origin -> add at (Origins.singleton origin)) graph.seeds;
  while not (Queue.is_empty queue) do
    let at = Queue.pop queue in
    let here = Hashtbl.find origins at in
    List.iter (fun next -> add next here) (Hashtbl.find_all graph.edges at);
    List.iter
      (fun next ->
        add next
          (Origins.filter_map
             (fun origin ->
               match origin with
               | Entered Listed -> None
               | Entered (Given at) -> Some (Entered (Read at))
               | Entered (Items _ | Read _ | Given_result | Unknown | Null) | Label _ | Literal _ | Cloned -> Some origin)
             here))
      (Hashtbl.find_all graph.read_out at);
    (* What an element holds is what reading its [props.children] yields where it is a fragment: a parameter's
       elements hold the elements contained in it; what a label holds, or what a caller puts into the result, the
       callers answer for with the label or the result; a fragment literal of this function holds the children its
       [make] builds, and any other literal of it nothing, since the elements in its props and children are not the
       element a clone clones nor what flattening yields; [null] and a list hold nothing of their own; anything else
       may hold any element. *)
    List.iter
      (fun next ->
        Origins.iter
          (fun origin ->
            match origin with
            | Literal loc when Hashtbl.mem graph.bodies loc -> (
                match List.exists (fun fragment -> Ppxlib.Location.compare fragment loc = 0) fragments with
                | true ->
                    let body = Hashtbl.find graph.bodies loc in
                    (match List.mem next (Hashtbl.find_all graph.edges body) with
                    | true -> ()
                    | false -> Hashtbl.add graph.edges body next);
                    add next (held body)
                | false -> ())
            | Entered (Given at | Items at | Read at) -> add next (Origins.singleton (Entered (Items at)))
            | Label _ | Entered Given_result -> add next (Origins.singleton origin)
            | Entered (Null | Listed) -> ()
            | Entered Unknown | Literal _ | Cloned -> add next (Origins.singleton (Entered Unknown)))
          here)
      (Hashtbl.find_all graph.contents at)
  done;
  held

(** A binding of the file whose elements the analysis follows as one piece. *)
type kind =
  | Component  (** A component's [makeProps]: its labels are origins. *)
  | Function  (** A function: its parameters and result are positions of its summary. *)
  | Value  (** Any other value bound at the level of a structure, which other modules can read and fill. *)
  | Effect  (** An expression evaluated for its effect. *)

(** Where a binding is: whether the file's interface or its own [.cmi] tells callers its fact. *)
type standing = Clonable | Unclonable

type piece = {
  kind : kind;
  expression : Typedtree.expression;
  named : (Ppxlib.Location.t * Ppxlib.Location.t * Types.type_expr * Env.t * Types.value_description option) option;
      (** The location of its pattern and of its name, its type, environment and description, for a binding of a name. *)
  path : string list;  (** From the file's module, for its interface. *)
  inside : [ `Structure | `Functor ];
}

type scope = { values : (string * int) list; modules : (string * scope) list }

(** What the cell of a memoized value melact-ppx wrote is given to keep. *)
let rec memoized (expression : Typedtree.expression) =
  match expression.exp_desc with
  | Typedtree.Texp_let (_, _, body) -> memoized body
  | Typedtree.Texp_match (_, cases, _, _) ->
      List.find_map
        (fun (case : Typedtree.computation Typedtree.case) ->
          match case.c_rhs.exp_desc with
          | Typedtree.Texp_apply ({ exp_desc = Typedtree.Texp_ident (path, _, _); exp_env; _ }, [ _; _; _; (_, Typedtree.Arg stored) ])
            when String.equal (value_name exp_env path) "Melact_runtime.Memo.store" ->
              Some stored
          | _ -> None)
        cases
  | _ -> None

(** What one round of the analysis of a piece found. *)
type found = {
  summary : (origin * target) list;
  cloned : string list;
  kept : Ppxlib.Location.t list;
  sites : (Ppxlib.Location.t * standing) list;
  labelled : (Ppxlib.Location.t * standing) list;  (** Elements given to cloned labels the exact trace could not see. *)
  calls : Ppxlib.Location.t list;
  bodies : (Ppxlib.Location.t * origin list) list;  (** What each JSX literal of the piece compiled clonable builds. *)
}

let analyse ~passes ~cloned ~interface ~components ~traced ~checked (structure : Typedtree.structure) =
  let pieces = ref [] and idents = Ident.Tbl.create 64 and scopes = Ident.Tbl.create 16 in
  let add piece =
    pieces := piece :: !pieces;
    List.length !pieces - 1
  in
  let rec module_structure (expression : Typedtree.module_expr) =
    match expression.mod_desc with
    | Typedtree.Tmod_structure inner -> `Structure inner
    | Typedtree.Tmod_constraint (inner, _, _, _) -> module_structure inner
    | Typedtree.Tmod_functor (_, body) -> (
        match module_structure body with `Structure inner | `Functor inner -> `Functor inner | `Opaque -> `Opaque)
    | Typedtree.Tmod_ident _ | Typedtree.Tmod_apply _ | Typedtree.Tmod_apply_unit _ | Typedtree.Tmod_unpack _ -> `Opaque
  in
  let rec collect path inside scope (items : Typedtree.structure) =
    List.fold_left
      (fun scope (item : Typedtree.structure_item) ->
        match item.str_desc with
        | Typedtree.Tstr_value (_, bindings) ->
            List.fold_left
              (fun scope (binding : Typedtree.value_binding) ->
                match binding.vb_pat.pat_desc with
                | Typedtree.Tpat_var (ident, name, _) ->
                    let kind =
                      match
                        ( List.exists
                            (fun (at, props) -> Ppxlib.Location.compare at binding.vb_loc = 0 && String.equal props name.txt)
                            components,
                          binding.vb_expr.exp_desc )
                      with
                      | true, _ -> Component
                      | false, Typedtree.Texp_function _ -> Function
                      | false, _ -> Value
                    in
                    let at =
                      add
                        {
                          kind;
                          expression = binding.vb_expr;
                          named =
                            Some
                              ( binding.vb_pat.pat_loc,
                                name.loc,
                                binding.vb_pat.pat_type,
                                binding.vb_pat.pat_env,
                                match Env.find_value (Path.Pident ident) items.str_final_env with
                                | exception Not_found -> None
                                | description -> Some description );
                          path = path @ [ name.txt ];
                          inside;
                        }
                    in
                    Ident.Tbl.replace idents ident at;
                    { scope with values = (name.txt, at) :: scope.values }
                | _ ->
                    ignore (add { kind = Value; expression = binding.vb_expr; named = None; path; inside });
                    scope)
              scope bindings
        | Typedtree.Tstr_eval (expression, _) ->
            ignore (add { kind = Effect; expression; named = None; path; inside });
            scope
        | Typedtree.Tstr_module binding -> modules path inside scope [ binding ]
        | Typedtree.Tstr_recmodule bindings -> modules path inside scope bindings
        | Typedtree.Tstr_include { incl_mod; _ } -> (
            match module_structure incl_mod with
            | `Structure inner -> collect path inside scope inner
            | `Functor inner -> collect path `Functor scope inner
            | `Opaque -> scope)
        | Typedtree.Tstr_primitive _ | Typedtree.Tstr_type _ | Typedtree.Tstr_typext _ | Typedtree.Tstr_exception _
        | Typedtree.Tstr_modtype _ | Typedtree.Tstr_open _ | Typedtree.Tstr_class _ | Typedtree.Tstr_class_type _
        | Typedtree.Tstr_attribute _ ->
            scope)
      scope items.str_items
  and modules path inside scope bindings =
    List.fold_left
      (fun scope (binding : Typedtree.module_binding) ->
        match (binding.mb_id, binding.mb_name.txt, module_structure binding.mb_expr) with
        | Some ident, Some name, `Structure inner ->
            let found = collect (path @ [ name ]) inside { values = []; modules = [] } inner in
            Ident.Tbl.replace scopes ident found;
            { scope with modules = (name, found) :: scope.modules }
        | _, _, `Functor inner ->
            ignore (collect path `Functor { values = []; modules = [] } inner);
            scope
        | _, _, (`Structure _ | `Opaque) -> scope)
      scope bindings
  in
  ignore (collect [] `Structure { values = []; modules = [] } structure);
  let pieces = Array.of_list (List.rev !pieces) in
  let rec scope_of (path : Path.t) =
    match path with
    | Path.Pident ident -> Ident.Tbl.find_opt scopes ident
    | Path.Pdot (owner, name) -> Option.bind (scope_of owner) (fun scope -> List.assoc_opt name scope.modules)
    | Path.Papply _ | Path.Pextra_ty _ -> None
  in
  let resolved (path : Path.t) =
    match path with
    | Path.Pident ident -> Ident.Tbl.find_opt idents ident
    | Path.Pdot (owner, name) -> Option.bind (scope_of owner) (fun scope -> List.assoc_opt name scope.values)
    | Path.Papply _ | Path.Pextra_ty _ -> None
  in
  let standing =
    Array.map
      (fun piece ->
        match
          ( piece.inside,
            piece.kind,
            match (piece.inside, piece.kind, piece.named) with
            | `Structure, (Component | Function), Some _ -> interface piece.path
            | (`Structure | `Functor), (Component | Function | Value | Effect), (Some _ | None) -> None )
        with
        | `Functor, (Component | Function | Value | Effect), _ -> fun _ -> Unclonable
        | `Structure, (Component | Function | Value | Effect), None -> fun _ -> Clonable
        | `Structure, Component, Some declared ->
            let labels = cloned declared in
            fun origin ->
              (match origin with
              | Label label when List.mem label labels -> Clonable
              | Label _ | Entered (Given _ | Items _ | Read _ | Given_result | Unknown | Null | Listed) | Literal _ | Cloned ->
                  Unclonable)
        | `Structure, (Function | Value | Effect), Some (declared : Types.value_description) ->
            let flows = Option.value ~default:[] (of_attributes declared.val_attributes) in
            let left source = List.exists (fun flow -> flow.source = source && flow.target = Into_clone) flows in
            fun origin ->
              (match origin with
              | Entered ((Given _ | Items _ | Given_result) as source) when left source -> Clonable
              (* What callers prove clonable of an argument holds of what is read out of it. *)
              | Entered (Read at) when left (Read at) || left (Given at) -> Clonable
              | Label _ | Entered (Given _ | Items _ | Read _ | Given_result | Unknown | Null | Listed) | Literal _ | Cloned ->
                  Unclonable))
      pieces
  in
  let clonable at origin =
    match origin with
    | Literal _ | Cloned -> Clonable
    | Entered (Unknown | Null | Listed) -> Unclonable
    | Label _ | Entered (Given _ | Items _ | Read _ | Given_result) -> standing.(at) origin
  in
  (* Given to a cloned label, [null] and a list of clonable items are as the exact trace takes them: what
     [React.Children] skips and reads through. *)
  let given_to_label at origin =
    match origin with
    | Entered (Null | Listed) -> Clonable
    | Literal _ | Cloned | Entered (Unknown | Given _ | Items _ | Read _ | Given_result) | Label _ -> clonable at origin
  in
  (* An external that reads a field of the one element it is given (melact-ppx keeps the path melange-ppx's encoding
     of the external hides) reads React's own fields of it, which hold no element, or its [props.children]. *)
  let projection env (description : Types.value_description) =
    let read =
      let open Ppxlib in
      let rec strings (expression : expression) =
        match expression.pexp_desc with
        | Pexp_construct ({ txt = Lident "[]"; _ }, None) -> Some []
        | Pexp_construct
            ( { txt = Lident "::"; _ },
              Some { pexp_desc = Pexp_tuple [ { pexp_desc = Pexp_constant (Pconst_string (name, _, _)); _ }; rest ]; _ } ) ->
            Option.map (List.cons name) (strings rest)
        | _ -> None
      in
      List.find_map
        (fun (attribute : Ocaml_common.Typedtree.attribute) ->
          match (attribute.attr_name.txt, attribute.attr_payload) with
          | found, PStr payload when String.equal found getter -> (
              match Ppxlib_ast.Selected_ast.of_ocaml Structure payload with
              | [ { pstr_desc = Pstr_eval (listed, _); _ } ] -> strings listed
              | _ -> None
              | exception _ -> None)
          | _ -> None)
        description.val_attributes
    in
    let rec head type_expr =
      match Types.get_desc (Ctype.expand_head_opt env type_expr) with
      | Types.Tpoly (inner, []) -> head inner
      | desc -> desc
    in
    match (description.val_kind, head description.val_type, read) with
    | Types.Val_prim _, Types.Tarrow (Asttypes.Nolabel, parameter, _, _), Some path -> (
        match head parameter with
        | Types.Tconstr (named, _, _) -> (
            match (Melhole_typed.Answer.name env named, path) with
            | "React.element", ([ "type" ] | [ "key" ] | [ "ref" ] | [ "props" ]) -> Some `Own_field
            | "React.element", [ "props"; "children" ] -> Some `Children
            | _, _ -> None)
        | _ -> None)
    | _, _, _ -> None
  in
  (* [passes] follows the elements, which reading an argument keeps, not the list reading drops: where the flows say
     the result is only read out of an argument, that stays, and [passes] does not give the argument itself. *)
  let overridden description flows =
    match passes description with
    | None -> flows
    | Some passed ->
        List.filter
          (fun (origin, target) ->
            match (origin, target) with
            | Entered (Read _), Into_result -> true
            | (Entered (Given _ | Items _ | Given_result | Unknown | Null | Listed) | Label _ | Literal _ | Cloned), Into_result -> false
            | (Entered _ | Label _ | Literal _ | Cloned), (Into _ | Into_clone) -> true)
          flows
        @ List.filter_map
            (fun { source; target } ->
              match source with
              | Given at
                when List.mem (Entered (Read at), Into_result) flows && not (List.mem (Entered (Given at), Into_result) flows) ->
                  None
              | Given _ | Items _ | Read _ | Given_result | Unknown | Null | Listed -> Some (Entered source, target))
            passed
  in
  let component env (description : Types.value_description) labels =
    let rec split at type_expr =
      match Types.get_desc (Ctype.expand_head_opt env type_expr) with
      | Types.Tarrow (label, _, result, _) -> (at, label) :: split (at + 1) result
      | _ -> []
    in
    let parameters = split 0 description.val_type in
    ( List.length parameters,
      List.concat_map
        (fun (at, label) ->
          match label with
          | Asttypes.Labelled given | Asttypes.Optional given ->
              [ (Entered (Given at), Into_result); (Entered Unknown, Into at) ]
              @ (match List.mem given labels with true -> [ (Entered (Given at), Into_clone) ] | false -> [])
          | Asttypes.Nolabel -> [])
        parameters )
  in
  (* The JSX literals of the file whose [make] returns what [React.Fragment.make] makes, keyed by [React.keyed] or
     not: fragments, by React's own contract, whose [props.children] are the elements they hold. *)
  let fragments =
    let rec fragment (built : Typedtree.expression) =
      match built.exp_desc with
      | Typedtree.Texp_function (_, Typedtree.Tfunction_body inner) | Typedtree.Texp_let (_, _, inner) | Typedtree.Texp_sequence (_, inner) ->
          fragment inner
      | Typedtree.Texp_apply ({ exp_desc = Typedtree.Texp_ident (path, _, _); exp_env; _ }, arguments) -> (
          match (value_name exp_env path, List.rev arguments) with
          | "React.Fragment.make", _ -> true
          | "React.keyed", (_, Typedtree.Arg keyed) :: _ -> fragment keyed
          | _, _ -> false)
      | _ -> false
    in
    let found = ref [] in
    let iterator =
      {
        Tast_iterator.default_iterator with
        expr =
          (fun self (expression : Typedtree.expression) ->
            (match expression.exp_desc with
            | Typedtree.Texp_apply ({ exp_desc = Typedtree.Texp_ident (path, _, _); exp_env; _ }, [ (_, Typedtree.Arg make) ])
              when String.equal (value_name exp_env path) "React.clonable" && fragment make ->
                found := expression.exp_loc :: !found
            | _ -> ());
            Tast_iterator.default_iterator.expr self expression);
      }
    in
    iterator.structure iterator structure;
    !found
  in
  let round summaries labels bodies =
    let rec described env path (description : Types.value_description) ~instance =
      match Option.map (fun at -> (at, pieces.(at).kind, pieces.(at).expression.exp_desc)) (resolved path) with
      (* A value of this file bound to another value is that value. *)
      | Some (_, Value, Typedtree.Texp_ident (other, _, bound)) -> described env other bound ~instance
      | Some (at, Function, _) ->
          let positions =
            let rec counted (expression : Typedtree.expression) =
              match expression.exp_desc with
              | Typedtree.Texp_function (parameters, Typedtree.Tfunction_body inner) -> List.length parameters + counted inner
              | Typedtree.Texp_function (parameters, Typedtree.Tfunction_cases _) -> List.length parameters + 1
              | _ -> 0
            in
            counted pieces.(at).expression
          in
          (`Summarized, positions, overridden description summaries.(at))
      | Some (at, Component, _) ->
          let positions, flows = component env description (List.sort_uniq String.compare (cloned description @ labels.(at))) in
          (`Component (cloned description @ labels.(at)), positions, flows)
      | Some (_, (Value | Effect), _) | None -> (
          match cloned description with
          | _ :: _ as found ->
              let positions, flows = component env description found in
              (`Component found, positions, flows)
          | [] -> (
              let entered flows = List.map (fun { source; target } -> (Entered source, target)) flows in
              match of_attributes description.val_attributes with
              | Some flows ->
                  (`Summarized, fst (scheme env description.val_type ~instance:(fun _ -> None)), overridden description (entered flows))
              | None -> (
                  match projection env description with
                  | Some `Own_field -> (`Summarized, 1, overridden description [])
                  | Some `Children -> (`Summarized, 1, overridden description [ (Entered (Items 0), Into_result) ])
                  | None ->
                      let positions, flows = scheme env description.val_type ~instance in
                      (`Typed, positions, overridden description (entered flows)))))
    in
    let analysed at piece =
      let graph =
        {
          size = 0;
          edges = Hashtbl.create 64;
          read_out = Hashtbl.create 4;
          contents = Hashtbl.create 4;
          bodies = Hashtbl.create 4;
          seeds = Hashtbl.create 16;
        }
      in
      let locals = Ident.Tbl.create 32 and local_modules = Ident.Tbl.create 4 and sinks = ref [] and targets = ref [] in
      let element_labels = ref [] in
      let sink at reached = sinks := (at, reached) :: !sinks in
      let unknown env type_expr =
        let made = typed graph env type_expr in
        Option.iter (fun made -> seed graph made.held (Entered Unknown)) made;
        made
      in
      let bind (pattern : _ Typedtree.general_pattern) source =
        List.iter
          (fun (ident, _, type_expr, _) ->
            let variable = typed graph pattern.pat_env type_expr in
            becomes graph source variable;
            Option.iter (Ident.Tbl.replace locals ident) variable)
          (Typedtree.pat_bound_idents_full pattern)
      in
      let local (path : Path.t) =
        match path with
        | Path.Pident ident -> Ident.Tbl.find_opt locals ident
        | Path.Pdot (Path.Pident owner, name) ->
            Option.bind (Ident.Tbl.find_opt local_modules owner) (fun values -> List.assoc_opt name values)
        | Path.Pdot _ | Path.Papply _ | Path.Pextra_ty _ -> None
      in
      (* What the function writes into what it is given is put into each argument. A function given as an argument
         reaches its parameter as the elements it returns and writes, which a parameter cannot tell apart. *)
      let given_to callee arguments result =
        Option.iter
          (fun callee ->
            List.iter
              (fun given ->
                Option.iter
                  (fun given ->
                    Option.iter
                      (fun into ->
                        edge graph given.held into.given;
                        Option.iter (fun from -> edge graph from.written into.given) given.put)
                      callee.put;
                    Option.iter
                      (fun into ->
                        edge graph callee.held into.given;
                        Option.iter (fun from -> edge graph from.written into.given) callee.put)
                      given.put)
                  given)
              arguments)
          callee;
        becomes graph callee result
      in
      let here_of (expression : Typedtree.expression) = typed graph expression.exp_env expression.exp_type in
      let rec value (expression : Typedtree.expression) =
        let here () = here_of expression in
        let constructed items =
          let made = here () in
          List.iter (fun item -> becomes graph (value item) made) items;
          made
        in
        match expression.exp_desc with
        | Typedtree.Texp_ident (path, _, description) -> (
            match local path with Some found -> Some found | None -> used expression path description)
        | Typedtree.Texp_constant _ -> None
        | Typedtree.Texp_let (flag, bindings, body) ->
            bound flag bindings;
            value body
        | Typedtree.Texp_function (parameters, body) -> lambda expression parameters body
        | Typedtree.Texp_apply (callee, arguments) -> applied expression callee arguments
        | Typedtree.Texp_match (scrutinee, cases, effects, _) ->
            let matched =
              (* The cell a memoized value is kept in holds what the [None] branch stores there. *)
              match (scrutinee.exp_desc, memoized expression) with
              | Typedtree.Texp_apply ({ exp_desc = Typedtree.Texp_ident (path, _, _); exp_env; _ }, [ _ ]), Some stored
                when String.equal (value_name exp_env path) "Melact_runtime.Memo.kept" ->
                  let kept = here_of scrutinee in
                  becomes graph (value stored) kept;
                  kept
              | _ -> value scrutinee
            and made = here () in
            List.iter
              (fun (case : Typedtree.computation Typedtree.case) ->
                let plain, raised = Typedtree.split_pattern case.c_lhs in
                Option.iter (fun pattern -> bind pattern matched) plain;
                Option.iter (fun (pattern : Typedtree.value Typedtree.general_pattern) -> bind pattern (unknown pattern.pat_env pattern.pat_type)) raised;
                Option.iter (fun guard -> ignore (value guard)) case.c_guard;
                becomes graph (value case.c_rhs) made)
              cases;
            List.iter (handled made) effects;
            made
        | Typedtree.Texp_try (body, handlers, effects) ->
            let made = here () in
            becomes graph (value body) made;
            List.iter (handled made) handlers;
            List.iter (handled made) effects;
            made
        | Typedtree.Texp_tuple items -> constructed (List.map snd items)
        | Typedtree.Texp_construct (_, _, items) -> constructed items
        | Typedtree.Texp_variant (_, item) -> constructed (Option.to_list item)
        | Typedtree.Texp_record { fields; extended_expression; _ } ->
            constructed
              (Option.to_list extended_expression
              @ List.filter_map
                  (fun (_, definition) ->
                    match definition with Typedtree.Overridden (_, item) -> Some item | Typedtree.Kept _ -> None)
                  (Array.to_list fields))
        | Typedtree.Texp_array (_, items) -> constructed items
        | Typedtree.Texp_lazy inner -> constructed [ inner ]
        | Typedtree.Texp_field (record, _, _) | Typedtree.Texp_atomic_loc (record, _, _) ->
            let made = here () in
            becomes graph (value record) made;
            made
        | Typedtree.Texp_setfield (record, _, _, item) ->
            (match (value record, value item) with
            | Some { put = Some put; _ }, Some given -> edge graph given.held put.given
            | (Some _ | None), (Some _ | None) -> ());
            None
        | Typedtree.Texp_ifthenelse (condition, yes, no) ->
            ignore (value condition);
            let made = here () in
            becomes graph (value yes) made;
            Option.iter (fun no -> becomes graph (value no) made) no;
            made
        | Typedtree.Texp_sequence (first, rest) ->
            ignore (value first);
            value rest
        | Typedtree.Texp_while (condition, body) ->
            ignore (value condition);
            ignore (value body);
            None
        | Typedtree.Texp_for (_, _, low, high, _, body) ->
            List.iter (fun inner -> ignore (value inner)) [ low; high; body ];
            None
        | Typedtree.Texp_assert (inner, _) ->
            ignore (value inner);
            here ()
        | Typedtree.Texp_unreachable -> None
        | Typedtree.Texp_struct_item (item, body) ->
            (match item.str_desc with
            | Typedtree.Tstr_module { mb_id = Some owner; mb_expr; _ } -> (
                match module_structure mb_expr with
                | `Structure inner ->
                    Ident.Tbl.replace local_modules owner
                      (List.concat_map
                         (fun (item : Typedtree.structure_item) ->
                           match item.str_desc with
                           | Typedtree.Tstr_value (flag, bindings) ->
                               bound flag bindings;
                               List.filter_map
                                 (fun ident -> Option.map (fun found -> (Ident.name ident, found)) (Ident.Tbl.find_opt locals ident))
                                 (Typedtree.let_bound_idents bindings)
                           | Typedtree.Tstr_eval (inner, _) ->
                               ignore (value inner);
                               []
                           | _ -> [])
                         inner.str_items)
                | `Functor _ | `Opaque -> ())
            | _ -> ());
            value body
        | Typedtree.Texp_send _ | Typedtree.Texp_new _ | Typedtree.Texp_instvar _ | Typedtree.Texp_setinstvar _
        | Typedtree.Texp_override _ | Typedtree.Texp_object _ | Typedtree.Texp_pack _ | Typedtree.Texp_letop _
        | Typedtree.Texp_extension_constructor _ ->
            (* What the analysis does not follow gives and takes anything. *)
            let made = unknown expression.exp_env expression.exp_type and inner = ref [] in
            let iterator = { Tast_iterator.default_iterator with expr = (fun _ found -> inner := found :: !inner) } in
            Tast_iterator.default_iterator.expr iterator expression;
            List.iter
              (fun found ->
                let given = value found in
                Option.iter
                  (fun given ->
                    Option.iter (fun made -> edge graph given.held made.held) made;
                    Option.iter (fun put -> seed graph put.given (Entered Unknown)) given.put)
                  given)
              !inner;
            made
      and handled made (case : Typedtree.value Typedtree.case) =
        bind case.c_lhs (unknown case.c_lhs.pat_env case.c_lhs.pat_type);
        Option.iter (fun guard -> ignore (value guard)) case.c_guard;
        becomes graph (value case.c_rhs) made
      and bound flag bindings =
        match flag with
        | Asttypes.Nonrecursive -> List.iter (fun (binding : Typedtree.value_binding) -> bind binding.vb_pat (value binding.vb_expr)) bindings
        | Asttypes.Recursive ->
            List.iter (fun (binding : Typedtree.value_binding) -> bind binding.vb_pat None) bindings;
            List.iter
              (fun (binding : Typedtree.value_binding) ->
                let made = value binding.vb_expr in
                List.iter
                  (fun ident -> becomes graph made (Ident.Tbl.find_opt locals ident))
                  (Typedtree.pat_bound_idents binding.vb_pat))
              bindings
      and lambda expression parameters body =
        let made = typed graph expression.exp_env expression.exp_type in
        (* What is given to the function reaches its parameters. What it puts into them it writes: that reaches the
           values its callers give it, not the elements it returns. *)
        let entered env type_expr =
          let parameter = typed graph env type_expr in
          (match (Option.bind made (fun made -> made.put), parameter) with
          | Some put, Some parameter ->
              edge graph put.given parameter.held;
              Option.iter (fun inside -> edge graph inside.given put.written) parameter.put
          | (Some _ | None), (Some _ | None) -> ());
          parameter
        in
        List.iter
          (fun (parameter : Typedtree.function_param) ->
            match parameter.fp_kind with
            | Typedtree.Tparam_pat pattern -> bind pattern (entered pattern.pat_env pattern.pat_type)
            | Typedtree.Tparam_optional_default (pattern, default) ->
                let entered = entered pattern.pat_env pattern.pat_type in
                becomes graph (value default) entered;
                bind pattern entered)
          parameters;
        (match body with
        | Typedtree.Tfunction_body inner -> becomes graph (value inner) made
        | Typedtree.Tfunction_cases { cases; _ } ->
            let matched = Option.bind (List.nth_opt cases 0) (fun (case : Typedtree.value Typedtree.case) -> entered case.c_lhs.pat_env case.c_lhs.pat_type) in
            List.iter
              (fun (case : Typedtree.value Typedtree.case) ->
                bind case.c_lhs matched;
                Option.iter (fun guard -> ignore (value guard)) case.c_guard;
                becomes graph (value case.c_rhs) made)
              cases);
        made
      and used expression path description =
        let made = typed graph expression.exp_env expression.exp_type in
        Option.iter
          (fun made ->
            let _, _, flows = described expression.exp_env path description ~instance:(fun _ -> None) in
            List.iter
              (fun (origin, target) ->
                (* What reaches the result the function returns; what reaches a parameter it writes. *)
                let out =
                  match target with
                  | Into_result -> Some made.held
                  | Into _ -> Option.map (fun put -> put.written) made.put
                  | Into_clone -> None
                in
                match (origin, target) with
                | Entered (Given _ | Given_result), (Into _ | Into_result) ->
                    Option.iter (fun put -> Option.iter (edge graph put.given) out) made.put
                | Entered (Items _), (Into _ | Into_result) ->
                    Option.iter (fun put -> Option.iter (edge graph (contained graph put.given)) out) made.put
                | Entered (Read _), (Into _ | Into_result) ->
                    Option.iter (fun put -> Option.iter (edge graph (read graph put.given)) out) made.put
                | (Entered (Unknown | Null | Listed) | Label _ | Literal _ | Cloned), (Into _ | Into_result) ->
                    Option.iter (fun out -> seed graph out origin) out
                | Entered (Given _ | Given_result), Into_clone ->
                    Option.iter (fun put -> sink put.given (Given_to_clone expression.exp_loc)) made.put
                | Entered (Items _), Into_clone ->
                    Option.iter (fun put -> sink (contained graph put.given) (Given_to_clone expression.exp_loc)) made.put
                | Entered (Read _), Into_clone ->
                    Option.iter (fun put -> sink (read graph put.given) (Given_to_clone expression.exp_loc)) made.put
                | (Entered (Unknown | Null | Listed) | Label _ | Literal _ | Cloned), Into_clone -> ())
              flows)
          made;
        made
      and applied expression callee arguments =
        let made = typed graph expression.exp_env expression.exp_type in
        let given () =
          List.map
            (fun (_, argument) -> match argument with Typedtree.Arg inner -> value inner | Typedtree.Omitted () -> None)
            arguments
        in
        match callee.exp_desc with
        | Typedtree.Texp_ident (path, _, description) -> (
            match (local path, value_name callee.exp_env path, arguments) with
            | Some found, _, _ ->
                given_to (Some found) (given ()) made;
                made
            | None, "React.cloneElement", [ (_, Typedtree.Arg element); (_, Typedtree.Arg props) ] ->
                let cloned = value element in
                ignore (value props);
                (match (List.exists (fun at -> Ppxlib.Location.compare at expression.exp_loc = 0) traced, cloned) with
                | false, Some cloned -> sink cloned.held (Clone_site expression.exp_loc)
                | true, (Some _ | None) | false, None -> ());
                Option.iter (fun made -> seed graph made.held Cloned) made;
                made
            | None, "React.clonable", [ (_, Typedtree.Arg make) ] ->
                Option.iter (fun built -> Hashtbl.replace graph.bodies expression.exp_loc built.held) (value make);
                Option.iter (fun made -> seed graph made.held (Literal expression.exp_loc)) made;
                made
            | None, _, _ -> called expression path description arguments made)
        | _ ->
            let callee = value callee in
            given_to callee (given ()) made;
            made
      and called (expression : Typedtree.expression) path description (arguments : (Asttypes.arg_label * Typedtree.apply_arg) list) made =
        let instance position =
          match position with
          | Result -> Some expression.exp_type
          | Parameter at -> (
              match List.nth_opt arguments at with
              | Some (_, Typedtree.Arg inner) -> Some inner.exp_type
              | Some (_, Typedtree.Omitted ()) | None -> None)
        in
        let stored position =
          Option.fold ~none:Inert ~some:(shape ~variables:Readable expression.exp_env) (instance position)
        in
        let kind, positions, flows = described expression.exp_env path description ~instance in
        (* What a function given at a position is given that can store elements. *)
        let storing at =
          match List.nth_opt arguments at with
          | Some (_, Typedtree.Arg inner) ->
              let rec parameters type_expr =
                match Types.get_desc (Ctype.expand_head_opt inner.exp_env type_expr) with
                | Types.Tarrow (_, parameter, result, _) -> (
                    match shape ~variables:Readable inner.exp_env parameter with
                    | Stored -> Stored
                    | Inert | Readable | Called -> parameters result)
                | _ -> Inert
              in
              parameters inner.exp_type
          | Some (_, Typedtree.Omitted ()) | None -> Inert
        in
        (* An argument that stores elements is the same value where the function returns it or hands it to a function
           it is given that takes such a value: what is put into it there is put into the argument. A type tells this
           variable by variable; a summary or a fact only position by position. *)
        let flows =
          flows
          @
          match kind with
          | `Typed | `Component _ -> []
          | `Summarized ->
          List.concat_map
              (fun (origin, target) ->
                match (origin, target) with
                | Entered (Given at), Into_result -> (
                    match (stored (Parameter at), stored Result) with
                    | Stored, Stored ->
                        (Entered Given_result, Into at)
                        :: List.filter_map
                             (fun (origin, target) ->
                               match target with Into_result -> Some (origin, Into at) | Into _ | Into_clone -> None)
                             flows
                    | (Inert | Readable | Called | Stored), (Inert | Readable | Called | Stored) -> [])
                | Entered (Given at), Into other -> (
                    match (stored (Parameter at), storing other) with
                    | Stored, Stored -> [ (Entered (Given other), Into at) ]
                    | (Inert | Readable | Called | Stored), (Inert | Readable | Called | Stored) -> [])
                | Entered (Given _), Into_clone
                | (Entered (Items _ | Read _ | Given_result | Unknown | Null | Listed) | Label _ | Literal _ | Cloned), (Into _ | Into_result | Into_clone) ->
                    [])
              flows
        in
        let evaluated =
          List.map
            (fun ((label, argument) : Asttypes.arg_label * Typedtree.apply_arg) ->
              match (argument, kind, label) with
              | Typedtree.Omitted (), _, _ -> None
              | Typedtree.Arg inner, `Component labels, (Asttypes.Labelled given | Asttypes.Optional given) when List.mem given labels ->
                  (* Each element given to a cloned label reaches the clone, as the exact trace checks it. *)
                  List.iter
                    (fun (item : Typedtree.expression) ->
                      let located = Option.fold ~none:item.exp_loc ~some:(fun (stored : Typedtree.expression) -> stored.exp_loc) (memoized item) in
                      match List.exists (fun at -> Ppxlib.Location.compare at located = 0) checked with
                      | true -> ()
                      | false -> Option.iter (fun found -> sink found.held (Given_to_label located)) (value item))
                    (items inner);
                  Some (inner, value inner)
              | Typedtree.Arg inner, (`Component _ | `Typed | `Summarized), (Asttypes.Nolabel | Asttypes.Labelled _ | Asttypes.Optional _) ->
                  Some (inner, value inner))
            arguments
        in
        let result =
          match List.length arguments > positions with
          | true -> Some { held = node graph; put = Some { given = node graph; written = node graph } }
          | false -> made
        in
        let position at =
          match (at < positions, List.nth_opt evaluated at) with
          | true, Some (Some (inner, found)) -> `Given (inner, found)
          | true, (Some None | None) | false, (Some _ | None) -> `Later
        in
        let rec entering source =
          match source with
          | Given at -> (
              match position at with
              | `Given (inner, found) -> Option.map (fun found -> (found.held, inner.Typedtree.exp_loc)) found
              | `Later -> Option.bind result (fun result -> Option.map (fun put -> (put.given, expression.exp_loc)) result.put))
          | Items at -> Option.map (fun (from, loc) -> (contained graph from, loc)) (entering (Given at))
          | Read at -> Option.map (fun (from, loc) -> (read graph from, loc)) (entering (Given at))
          | Given_result -> Option.bind result (fun result -> Option.map (fun put -> (put.given, expression.exp_loc)) result.put)
          | Unknown | Null | Listed -> None
        in
        let leaving target =
          match target with
          | Into at -> (
              match position at with
              | `Given (_, found) -> Option.bind found (fun found -> Option.map (fun put -> put.given) found.put)
              | `Later -> Option.map (fun result -> result.held) result)
          | Into_result -> Option.map (fun result -> result.held) result
          | Into_clone -> None
        in
        (* A literal of a function of this file builds here what it builds there, from what this call gives. *)
        (match Option.map (fun at -> (at, pieces.(at).kind)) (resolved path) with
        | Some (callee, Function) ->
            List.iter
              (fun (loc, built) ->
                let body =
                  match Hashtbl.find_opt graph.bodies loc with
                  | Some body -> body
                  | None ->
                      let body = node graph in
                      Hashtbl.replace graph.bodies loc body;
                      body
                in
                List.iter
                  (fun origin ->
                    match origin with
                    | Entered ((Given _ | Items _ | Read _ | Given_result) as source) ->
                        Option.iter (fun (from, _) -> edge graph from body) (entering source)
                    | Entered (Unknown | Null | Listed) | Literal _ | Cloned -> seed graph body origin
                    | Label _ -> ())
                  built)
              bodies.(callee)
        | Some (_, (Component | Value | Effect)) | None -> ());
        List.iter
          (fun (origin, target) ->
            match (origin, target, kind) with
            | Entered ((Given _ | Items _ | Read _ | Given_result) as source), Into_clone, (`Typed | `Summarized) ->
                Option.iter (fun (at, loc) -> sink at (Given_to_clone loc)) (entering source)
            | (Entered (Given _ | Items _ | Read _ | Given_result) | Entered (Unknown | Null | Listed) | Label _ | Literal _ | Cloned), Into_clone, `Component _
            | (Entered (Unknown | Null | Listed) | Label _ | Literal _ | Cloned), Into_clone, (`Typed | `Summarized) ->
                ()
            | Entered ((Given _ | Items _ | Read _ | Given_result) as source), (Into _ | Into_result), (`Typed | `Summarized | `Component _) -> (
                (match (entering source, leaving target) with
                | Some (from, _), Some into -> edge graph from into
                | (Some _ | None), (Some _ | None) -> ());
                (* What a function given here writes into what it is given is put into the argument this call hands it
                   as a parameter, and comes out into nothing else. *)
                match (source, target) with
                | Given at, Into other -> (
                    match (position at, position other) with
                    | `Given (_, Some { put = Some from; _ }), `Given (_, Some { put = Some into; _ }) ->
                        edge graph from.written into.given
                    | (`Given _ | `Later), (`Given _ | `Later) -> ())
                | (Given _ | Items _ | Read _ | Given_result | Unknown | Null | Listed), (Into _ | Into_result | Into_clone) -> ())
            | (Entered (Unknown | Null | Listed) | Label _ | Literal _ | Cloned), (Into _ | Into_result), (`Typed | `Summarized | `Component _) ->
                Option.iter (fun into -> seed graph into origin) (leaving target))
          flows;
        (match List.length arguments > positions with
        | true ->
            given_to result (List.filteri (fun at _ -> at >= positions) (List.map (Option.map snd) evaluated |> List.map Option.join)) made
        | false -> ());
        made
      in
      let rec entered at (expression : Typedtree.expression) =
        let seeded env type_expr label at =
          let parameter = typed graph env type_expr in
          Option.iter
            (fun parameter ->
              match (piece.kind, label) with
              | Component, (Asttypes.Labelled given | Asttypes.Optional given) -> (
                  seed graph parameter.held (Label given);
                  (* Only a label its callers give elements can have them compiled clonable where they write them, as
                     the exact trace decides: an element, an array, a list or an option of them, or a type variable a
                     caller may give one as. A label of any other type is not cloned, whatever the analysis of the
                     functions it is given to lets reach a clone. *)
                  let rec element type_expr =
                    match Types.get_desc (Ctype.expand_head_opt env type_expr) with
                    | Types.Tvar _ | Types.Tunivar _ -> true
                    | Types.Tconstr (path, [], _) -> String.equal (Melhole_typed.Answer.name env path) "React.element"
                    | Types.Tconstr (path, [ item ], _)
                      when List.exists (Path.same path) [ Predef.path_array; Predef.path_list; Predef.path_option ] ->
                        element item
                    | _ -> false
                  in
                  match element type_expr with true -> element_labels := given :: !element_labels | false -> ())
              | Component, Asttypes.Nolabel -> ()
              | (Function | Value | Effect), (Asttypes.Nolabel | Asttypes.Labelled _ | Asttypes.Optional _) ->
                  seed graph parameter.held (Entered (Given at));
                  Option.iter (fun put -> targets := (Into at, put.given) :: !targets) parameter.put)
            parameter;
          parameter
        in
        let finished found =
          Option.iter
            (fun found ->
              targets := (Into_result, found.held) :: !targets;
              Option.iter (fun put -> seed graph put.given (Entered Given_result)) found.put)
            found
        in
        match expression.exp_desc with
        | Typedtree.Texp_function (parameters, body) -> (
            let at =
              List.fold_left
                (fun at (parameter : Typedtree.function_param) ->
                  (match parameter.fp_kind with
                  | Typedtree.Tparam_pat pattern -> bind pattern (seeded pattern.pat_env pattern.pat_type parameter.fp_arg_label at)
                  | Typedtree.Tparam_optional_default (pattern, default) ->
                      let parameter = seeded pattern.pat_env pattern.pat_type parameter.fp_arg_label at in
                      becomes graph (value default) parameter;
                      bind pattern parameter);
                  at + 1)
                at parameters
            in
            match body with
            | Typedtree.Tfunction_body ({ exp_desc = Typedtree.Texp_function _; _ } as inner) -> entered at inner
            | Typedtree.Tfunction_body inner -> finished (value inner)
            | Typedtree.Tfunction_cases { cases; _ } ->
                let matched =
                  Option.bind (List.nth_opt cases 0) (fun (case : Typedtree.value Typedtree.case) ->
                      seeded case.c_lhs.pat_env case.c_lhs.pat_type Asttypes.Nolabel at)
                in
                let made =
                  Option.bind (List.nth_opt cases 0) (fun (case : Typedtree.value Typedtree.case) ->
                      typed graph case.c_rhs.exp_env case.c_rhs.exp_type)
                in
                List.iter
                  (fun (case : Typedtree.value Typedtree.case) ->
                    bind case.c_lhs matched;
                    Option.iter (fun guard -> ignore (value guard)) case.c_guard;
                    becomes graph (value case.c_rhs) made)
                  cases;
                finished made)
        | _ -> finished (value expression)
      in
      (match piece.kind with
      | Component | Function -> entered 0 piece.expression
      | Value -> (
          let found = value piece.expression in
          match (piece.inside, piece.expression.exp_desc, Types.get_desc (Ctype.expand_head_opt piece.expression.exp_env piece.expression.exp_type)) with
          (* A function of a structure bound to another carries its fact, or its type, by which another module's calls
             are checked. *)
          | `Structure, Typedtree.Texp_ident _, Types.Tarrow _ -> ()
          (* Another module can read the value and put anything into it. *)
          | (`Structure | `Functor), _, _ -> Option.iter (fun found -> Option.iter (fun put -> seed graph put.given (Entered Unknown)) found.put) found)
      | Effect -> ignore (value piece.expression));
      let origins = propagated graph fragments in
      let reached = List.map (fun (node, reached) -> (reached, Origins.elements (origins node))) !sinks in
      let everywhere = List.concat_map snd reached in
      {
        summary =
          List.sort_uniq compare
            (List.concat_map
               (fun (target, node) ->
                 List.filter_map
                   (fun origin -> match origin with Label _ -> None | Entered _ | Literal _ | Cloned -> Some (origin, target))
                   (Origins.elements (origins node)))
               !targets
            @ List.filter_map
                (fun origin ->
                  match origin with
                  | Entered (Given _ | Items _ | Read _ | Given_result) -> Some (origin, Into_clone)
                  | Entered (Unknown | Null | Listed) | Label _ | Literal _ | Cloned -> None)
                everywhere);
        cloned =
          List.sort_uniq String.compare
            (List.filter_map
               (fun origin ->
                 match origin with
                 | Label label when List.mem label !element_labels -> Some label
                 | Label _ | Entered _ | Literal _ | Cloned -> None)
               everywhere);
        kept =
          List.filter_map (fun origin -> match origin with Literal loc -> Some loc | Entered _ | Label _ | Cloned -> None) everywhere;
        sites =
          List.filter_map
            (fun (reached, found) ->
              match reached with
              | Clone_site loc ->
                  (* An element whose only origins are clones, or none, may come from where the analysis does not look:
                     a clone's result is found by its type wherever elements meet, and proves no flow. *)
                  Some
                    ( loc,
                      match
                        ( List.exists
                            (fun origin ->
                              match origin with
                              | Label _ | Entered (Given _ | Items _ | Read _ | Given_result) | Literal _ -> true
                              | Entered (Unknown | Null | Listed) | Cloned -> false)
                            found,
                          List.for_all (fun origin -> clonable at origin = Clonable) found )
                      with
                      | true, true -> Clonable
                      | false, (true | false) | true, false -> Unclonable )
              | Given_to_label _ | Given_to_clone _ -> None)
            reached;
        labelled =
          List.filter_map
            (fun (reached, found) ->
              match reached with
              | Given_to_label loc ->
                  Some
                    ( loc,
                      match (found, List.for_all (fun origin -> given_to_label at origin = Clonable) found) with
                      | _ :: _, true -> Clonable
                      | [], (true | false) | _ :: _, false -> Unclonable )
              | Clone_site _ | Given_to_clone _ -> None)
            reached;
        calls =
          List.filter_map
            (fun (reached, found) ->
              match reached with
              | Given_to_clone loc when List.exists (fun origin -> clonable at origin = Unclonable) found -> Some loc
              | Given_to_clone _ | Clone_site _ | Given_to_label _ -> None)
            reached;
        bodies = List.sort compare (Hashtbl.fold (fun loc body found -> (loc, Origins.elements (origins body)) :: found) graph.bodies []);
      }
    in
    Array.mapi analysed pieces
  in
  let rec settled count summaries labels bodies =
    let found = round summaries labels bodies in
    let next_summaries = Array.map (fun found -> found.summary) found
    and next_labels = Array.map (fun found -> found.cloned) found
    and next_bodies = Array.map (fun found -> found.bodies) found in
    match (next_summaries = summaries && next_labels = labels && next_bodies = bodies, count) with
    | true, _ -> `Settled found
    | false, 0 -> `Unsettled found
    | false, _ -> settled (count - 1) next_summaries next_labels next_bodies
  in
  let outcome = settled 64 (Array.map (fun _ -> []) pieces) (Array.map (fun _ -> []) pieces) (Array.map (fun _ -> []) pieces) in
  let found = match outcome with `Settled found | `Unsettled found -> found in
  let all = Array.to_list found in
  (* A place analysed more than once is clonable when it is everywhere. *)
  let everywhere standings =
    List.sort_uniq compare
      (List.filter_map
         (fun (loc, _) ->
           match List.for_all (fun (other, standing) -> Ppxlib.Location.compare other loc <> 0 || standing = Clonable) standings with
           | true -> Some loc
           | false -> None)
         standings)
  in
  {
    labels =
      List.filter_map
        (fun at ->
          match (pieces.(at).kind, pieces.(at).named, found.(at).cloned) with
          | Component, Some (pattern, _, _, _, _), (_ :: _ as labels) -> Some (pattern, labels)
          | Component, (Some _ | None), _ | (Function | Value | Effect), _, _ -> None)
        (List.init (Array.length pieces) Fun.id);
    literals = List.sort_uniq compare (List.concat_map (fun found -> found.kept) all);
    plain = (match outcome with `Unsettled _ -> [] | `Settled _ -> everywhere (List.concat_map (fun found -> found.sites) all));
    reported = List.sort_uniq compare (List.concat_map (fun found -> found.calls) all);
    accepted = (match outcome with `Unsettled _ -> [] | `Settled _ -> everywhere (List.concat_map (fun found -> found.labelled) all));
    packed =
      (* What a function leaves its callers to prove clonable: by its fact, or by this analysis for one of this file. *)
      (let left (description : Types.value_description) =
         ( List.filter
             (fun flow -> match flow.target with Into_clone -> true | Into _ | Into_result -> false)
             (Option.value
                ~default:
                  (List.concat_map
                     (fun at ->
                       match pieces.(at).named with
                       | Some (pattern, _, _, _, _) when Ppxlib.Location.compare pattern description.val_loc = 0 ->
                           List.filter_map
                             (fun (origin, target) ->
                               match origin with Entered source -> Some { source; target } | Label _ | Literal _ | Cloned -> None)
                             found.(at).summary
                       | Some _ | None -> [])
                     (List.init (Array.length pieces) Fun.id))
                (of_attributes description.val_attributes)),
           cloned description )
       in
       let values env module_type =
         match Mtype.scrape env (Env.scrape_alias env module_type) with
         | exception _ -> []
         | Types.Mty_signature items ->
             List.filter_map
               (fun (item : Types.signature_item) ->
                 match item with
                 | Types.Sig_value (ident, description, _) -> Some (Ident.name ident, description)
                 | Types.Sig_type _ | Types.Sig_typext _ | Types.Sig_module _ | Types.Sig_modtype _ | Types.Sig_class _
                 | Types.Sig_class_type _ ->
                     None)
               items
         | Types.Mty_ident _ | Types.Mty_functor _ | Types.Mty_alias _ -> []
       in
       let rec own (expression : Typedtree.module_expr) =
         match expression.mod_desc with
         | Typedtree.Tmod_constraint (inner, _, _, _) -> own inner
         | Typedtree.Tmod_ident _ | Typedtree.Tmod_structure _ | Typedtree.Tmod_functor _ | Typedtree.Tmod_apply _
         | Typedtree.Tmod_apply_unit _ | Typedtree.Tmod_unpack _ ->
             expression
       in
       let reported = ref [] in
       let iterator =
         {
           Tast_iterator.default_iterator with
           expr =
             (fun self (expression : Typedtree.expression) ->
               (match (expression.exp_desc, Types.get_desc (Ctype.expand_head_opt expression.exp_env expression.exp_type)) with
               | Typedtree.Texp_pack packed, Types.Tpackage { pack_path; _ } -> (
                   let declared = values expression.exp_env (Types.Mty_ident pack_path) in
                   match
                     List.exists
                       (fun (name, description) ->
                         let flows, labels = left description in
                         Option.fold ~none:false
                           ~some:(fun declared ->
                             let declared_flows, declared_labels = left declared in
                             List.exists (fun flow -> not (List.mem flow declared_flows)) flows
                             || List.exists (fun label -> not (List.mem label declared_labels)) labels)
                           (List.assoc_opt name declared))
                       (values expression.exp_env (own packed).mod_type)
                   with
                   | true -> reported := expression.exp_loc :: !reported
                   | false -> ())
               | _ -> ());
               Tast_iterator.default_iterator.expr self expression);
         }
       in
       iterator.structure iterator structure;
       !reported);
    facts =
      (match outcome with
      | `Unsettled _ -> []
      | `Settled _ ->
          let rec fact at =
              match (pieces.(at).kind, pieces.(at).inside, pieces.(at).named, pieces.(at).expression.exp_desc) with
              (* A value bound to another value carries its fact: the one this file derives for it, or the one it has. *)
              | Value, `Structure, Some (_, name, _, _, _), Typedtree.Texp_ident (path, _, bound) ->
                  Option.map
                    (fun flows -> (name, flows))
                    (match resolved path with Some other -> Option.map snd (fact other) | None -> of_attributes bound.val_attributes)
              | Function, `Structure, Some (_, name, type_expr, env, description), _ -> (
                  (* A fact on the result replaces what either says of it, at every call, but what is read out of an
                     argument. *)
                  let unpassed flows =
                    match Option.bind description passes with
                    | None -> flows
                    | Some _ ->
                        List.filter
                          (fun flow ->
                            match (flow.source, flow.target) with
                            | Read _, Into_result -> true
                            | (Given _ | Items _ | Given_result | Unknown | Null | Listed), Into_result -> false
                            | (Given _ | Items _ | Read _ | Given_result | Unknown | Null | Listed), (Into _ | Into_clone) -> true)
                          flows
                  in
                  (* A literal compiled clonable stands, to another file, for what its [make] builds, the elements it
                     holds included: it is clonable itself. A fragment the file does not compile clonable stands for
                     its children, which a flatten or a clone through its key reaches, as React's. Any other literal is
                     unknown to another file. A clone's result needs no origin. *)
                  let rec exported seen origin =
                    match origin with
                    | Entered source -> [ source ]
                    | Literal loc -> (
                        let listed = List.exists (fun other -> Ppxlib.Location.compare other loc = 0) in
                        match
                          ( listed seen,
                            List.find_map
                              (fun (other, built) -> match Ppxlib.Location.compare other loc with 0 -> Some built | _ -> None)
                              found.(at).bodies,
                            List.exists (fun found -> listed found.kept) all,
                            listed fragments )
                        with
                        | true, _, _, _ -> []
                        | false, Some built, true, _ | false, Some built, false, true -> List.concat_map (exported (loc :: seen)) built
                        | false, Some _, false, false | false, None, (true | false), (true | false) -> [ Unknown ])
                    | Label _ | Cloned -> []
                  in
                  let summary =
                    List.sort_uniq compare
                      (List.concat_map
                         (fun (origin, target) -> List.map (fun source -> { source; target }) (exported [] origin))
                         found.(at).summary)
                  in
                  match unpassed summary = unpassed (List.sort_uniq compare (snd (scheme env type_expr ~instance:(fun _ -> None)))) with
                  | true -> None
                  | false -> Some (name, summary))
              | Function, (`Structure | `Functor), _, _ | (Component | Value | Effect), _, _, _ -> None
          in
          List.filter_map fact (List.init (Array.length pieces) Fun.id));
  }
