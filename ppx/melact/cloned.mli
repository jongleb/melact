(** Which labels of a component reach [React.cloneElement], as a fact on its [makeProps] that callers read from its [.cmi]. *)

(** What a value given to a cloned label is: an element, or an option of one, given to an optional label as [?label]. *)
type given = Element | Optional

(** What the exact typed scan of a component found. *)
type t = {
  labels : string list;  (** The labels whose elements reach a clone, directly or through another component's cloned label. *)
  traced : Ppxlib.Location.t list;  (** The [React.cloneElement] calls whose element comes, on every path, from labels or literals. *)
  literals : Ppxlib.Location.t list;  (** The JSX literals whose elements reach one of those calls. *)
  misses : (Ppxlib.Location.t * given) list;
      (** Values given to a label their component clones, from somewhere the scan cannot see as JSX. *)
  checked : Ppxlib.Location.t list;  (** Elements given to a label their component clones, traced to labels or literals. *)
}

(** Decides, before the file is rewritten, which literals and labels the untyped pass nominates: every literal written
    as a value and every label of its components when the file clones or uses a value whose fact clones, those the
    untyped trace sees otherwise, which follows a call of a function the file binds into the literals it returns.
    [props] names the props builder of a component bound with this name. *)
val nominate : props:(string -> string) -> Ppxlib.structure -> unit

(** Labels the untyped pass nominates, for sites the typed pass then decides. *)
val candidates : of_component:(Ppxlib.longident -> string list) -> Ppxlib.expression -> string list

(** JSX literals of these bindings whose elements may reach a clone, for sites the typed pass then decides. *)
val literals : of_component:(Ppxlib.longident -> string list) -> Ppxlib.value_binding list -> Ppxlib.Location.t list

val fact : loc:Ppxlib.location -> string list -> Ppxlib.attribute

(** The cloned labels a compiled component's [makeProps] records, looked up before typing. *)
val imported : Ppxlib.longident -> string list

(** A binding with the [[@@melact.passes]] or [[@@melact.flows]] written on it moved onto its name, where the type checker
    keeps it on the value and in the [.cmi]. *)
val declared : Ppxlib.value_binding -> Ppxlib.value_binding

(** The component bindings of the file being rewritten: where each is, and the name of its [makeProps]. *)
val components : (Ppxlib.Location.t * string) list ref

(** The exact typed scan of every component binding of a file, by binding location, in file order. *)
val in_file : Melhole_typed.File.t -> (Ppxlib.Location.t * t) list

(** The exact typed scan of a whole file: every traced call and every literal it clones, in components or not. *)
val whole : Melhole_typed.File.t -> t

(** The labels the fact of the component bound at this location records: those the exact scan finds, and those whose
    elements the may-analysis finds may reach a clone it leaves untraced. *)
val labels : Melhole_typed.File.t -> Ppxlib.Location.t -> string list

(** The clones compiled as [React.cloneElement]: traced, or whose elements may come only from labels, arguments, literals
    and clones; any other becomes [cloneElementUntraced]. *)
val plain : Melhole_typed.File.t -> Ppxlib.Location.t list

(** The JSX literals compiled clonable: those a traced clone clones and those that may reach any clone. *)
val kept : Melhole_typed.File.t -> Ppxlib.Location.t list

(** The cloned labels of the [makeProps] a typed identifier names: its fact, or this file's scans. *)
val known : Melhole_typed.File.t -> Ocaml_common.Types.value_description -> string list

(** A typed file's structure with every element in [misses] wrapped in [React.unclonable], an option of one mapped
    through it, and every value the
    may-analysis reports given to a function that clones it in [React.unclonableArgument], whose alerts report them;
    every function that returns one of its arguments marked [[@melact.passes]] and every function whose summary says
    more than its type marked [[@melact.flows]], for the [.cmi]. *)
val flagged : Melhole_typed.File.t -> Ppxlib.structure -> Ppxlib.structure
