(** Where the elements of a value may come from and where they may go, over a typed file: the may-analysis that, beside
    the exact trace of [Cloned], finds the labels, arguments and literals that may reach a clone. *)

(** Where elements enter a function a fact describes. *)
type source =
  | Given of int  (** The argument at this position, or what the function given there returns. *)
  | Items of int
      (** The elements the argument at this position contains: its elements' [props.children], theirs, and so on.
          Written [items 0]. *)
  | Read of int
      (** The elements read out of the argument at this position, as [React.Children.toArray] reads them: every
          element it may hold but a list, which is read through. Written [read 0]. *)
  | Given_result  (** What a caller later puts into the result: arguments of a returned function, items of a returned array. *)
  | Unknown  (** An element made where no analysis looks: JavaScript, another module's value, a new element. *)
  | Null  (** [React.null]. *)
  | Listed
      (** A new element made of what else flows here, as its items: what [React.Children] reads through, never cloned
          itself. Written [list]. *)

(** Where the function puts them. *)
type target =
  | Into of int  (** Into the argument at this position: a function it calls with them, an array it fills. *)
  | Into_result
  | Into_clone  (** To a clone: [React.cloneElement], a label a component clones, an argument a function clones. *)

type flow = { source : source; target : target }

(** What the analysis found in a file, for what the exact trace left untraced. *)
type t = {
  labels : (Ppxlib.Location.t * string list) list;
      (** By the location of each component's [makeProps] name: its labels whose elements may reach a clone. *)
  literals : Ppxlib.Location.t list;  (** JSX literals, compiled clonable, whose elements may reach a clone. *)
  plain : Ppxlib.Location.t list;
      (** Clones the exact trace does not trace whose elements may come only from labels, arguments, literals and clones. *)
  reported : Ppxlib.Location.t list;
      (** Values given to a function that may clone their elements, some of which may come from where none is clonable. *)
  accepted : Ppxlib.Location.t list;
      (** Elements given to a label a component clones that the exact trace could not see, every element of which may
          come only from labels, arguments, literals, clones, [null] or lists of them. *)
  packed : Ppxlib.Location.t list;
      (** Modules packed as first-class values under a package type that lacks the fact by which a function of theirs
          leaves elements it clones to its callers: no caller through that type is checked. *)
  facts : (Ppxlib.Location.t * flow list) list;
      (** By the location of a function's name: the fact its binding records, where its type alone says less. *)
}

val name : string

(** The [[@melact.flows [(0, result); (items 0, result); (read 0, result); (1, clone); (unknown, 1)]]] a binding,
    [external] or [val] records. *)
val of_attributes : Ocaml_common.Typedtree.attributes -> flow list option

(** Applied to an implementation before melange-ppx, which hides an external's attributes in its own encoding: an
    external that reads a field, [[@mel.get]] under its [[@mel.scope]]s, keeps the path it reads from its argument as
    [[@melact.get ["props"; "children"]]], from which the analysis tells what reads an element's own fields. *)
val getters : Ppxlib.Ast_traverse.map

val fact : loc:Ppxlib.location -> flow list -> Ppxlib.attribute

(** The name of a value path from the top, as written in a library: [React.cloneElement], [Belt_Array.keep]. *)
val value_name : Ocaml_common.Env.t -> Ocaml_common.Path.t -> string

(** The elements a value given to a cloned label stands for, each checked on its own: the items of an array written
    there, or given to a function whose fact makes its result a list of them ([(0, result); (list, result)], as
    [React.array]); the value itself otherwise. *)
val items : Ocaml_common.Typedtree.expression -> Ocaml_common.Typedtree.expression list

(** [passes] reads the [[@melact.passes]] fact of a value as flows into its result, which replace those its type or
    another fact gives; [cloned] the labels a component's [makeProps] clones by its fact or the exact trace; [interface]
    finds a value of this file's interface by its path from the file's module, when the file has one; [components] are
    the component bindings by location and [makeProps] name; [traced] and [checked] the clones and the elements given
    to cloned labels the exact trace decided, which this analysis leaves alone. *)
val analyse :
  passes:(Ocaml_common.Types.value_description -> flow list option) ->
  cloned:(Ocaml_common.Types.value_description -> string list) ->
  interface:(string list -> Ocaml_common.Types.value_description option) ->
  components:(Ppxlib.Location.t * string) list ->
  traced:Ppxlib.Location.t list ->
  checked:Ppxlib.Location.t list ->
  Ocaml_common.Typedtree.structure ->
  t
