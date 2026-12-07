(** reason-react's [React] module for Melact's native server build ([melact-ppx -server]): the
    portable part of reason-react's API, with OCaml records where reason-react has JavaScript
    objects. Components
    render once, when their HTML is written, with their hooks' initial values; effects never run.
    Every hook takes the key of its call site first; melact-ppx inserts it, so source code calls
    [React.useState init] exactly as with reason-react. *)

(** A piece of UI. *)
type element

external of_child : Melhole_server.child -> element = "%identity" [@@melact.passes [ 0 ]] [@@melact.flows [ (0, result) ]]
external to_child : element -> Melhole_server.child = "%identity" [@@melact.passes [ 0 ]] [@@melact.flows [ (0, result) ]]

(** Called once by every file melact-ppx compiles. reason-react's [React] has no such value, so a
    build where its [React] shadows Melact's fails to compile, or, if only the JavaScript import went
    to reason-react's file, fails as the module loads, with this name in the message. *)
val reason_react_is_also_in_this_build_remove_it : unit -> unit

val null : element [@@melact.flows [ (null, result) ]]
val string : string -> element
val int : int -> element
val float : float -> element
val array : element array -> element [@@melact.flows [ (0, result); (list, result) ]]
val list : element list -> element [@@melact.flows [ (0, result); (list, result) ]]

(** A mutable box that survives renders. *)
type 'value ref = { mutable current : 'value }

(** What renders ['props] into ['return]; reason-react's own shape, so plain functions are components. *)
type ('props, 'return) componentLike = 'props -> 'return

(** What a hook gives back as a function; reason-react's name for it. *)
type ('input, 'output) callback = 'input -> 'output

(** A component: a function of its props. *)
type 'props component = ('props, element) componentLike

external component : ('props, element) componentLike -> 'props component = "%identity"

(** A [[@react.component]]'s props: the element [makeProps] builds, typed by its labels ([< x : unit; y : unit option >]). *)
type 'labels props = Props of element [@@unboxed]

module Context : sig
  (** A value passed down to every component below its provider. *)
  type 'value t = Context of 'value Melact_server.Context.t [@@unboxed]

  (** A provider's props: a record, where reason-react has a JavaScript object. *)
  type 'value props = { value : 'value; children : element }

  val makeProps : value:'value -> children:element -> unit -> 'value props
  val provider : 'value t -> 'value props component
end

module Fragment : sig
  type props = { children : element }

  val makeProps : children:element -> ?key:string -> unit -> props [@@melact.flows [ (0, result) ]]
  val make : props component [@@melact.passes [ 0 ]] [@@melact.flows [ (0, result) ]]
end

module StrictMode : sig
  type props = { children : element }

  val makeProps : children:element -> ?key:string -> unit -> props
  val make : props component
end

module Suspense : sig
  type props = { children : element option; fallback : element option }

  val makeProps : ?children:element -> ?fallback:element -> ?key:string -> unit -> props
  val make : props component
end

module Children : sig
  val map : element -> (element -> element) -> element [@@melact.flows [ (0, 1); (1, result); (unknown, result) ]]
  val mapWithIndex : element -> (element -> int -> element) -> element [@@melact.flows [ (0, 1); (1, result); (unknown, result) ]]
  val forEach : element -> (element -> unit) -> unit [@@melact.flows [ (0, 1) ]]
  val forEachWithIndex : element -> (element -> int -> unit) -> unit [@@melact.flows [ (0, 1) ]]
  val count : element -> int
  val only : element -> element [@@melact.passes [ 0 ]]
  val toArray : element -> element array [@@melact.flows [ (read 0, result) ]]
end

module Ref : sig
  val current : 'value ref -> 'value
  val setCurrent : 'value ref -> 'value -> unit
end

val createRef : unit -> 'value option ref
val isValidElement : element -> bool
val createElement : 'props component -> 'props -> element

(** [createElement] with children: a DOM element from [ReactDOM.stringToComponent] gets them as its
    children; a component gets the props it was given. *)
val createElementVariadic : 'props component -> 'props -> element array -> element

val jsx : 'props component -> 'props -> element
val jsxs : 'props component -> 'props -> element
val jsxKeyed : 'props component -> 'props -> ?key:string -> unit -> element
val jsxsKeyed : 'props component -> 'props -> ?key:string -> unit -> element

(** Fails natively: a clone needs the props objects of a Melange build. *)
val cloneElement : element -> 'props -> element
[@@alert unsupported "melact: React.cloneElement fails on the native server: render the cloned elements on a Melange server or on the client"]

(** Props a clone gives over an element's own; natively there are none, since [cloneElement] fails. *)
type overrides

val clonable : (overrides -> element) -> element
val recording : string array -> 'f -> 'f
val describing : 'props -> element array -> 'props
val overriding : overrides -> string -> 'value option [@@melact.passes []]
val overriding_optional : overrides -> string -> 'value option option [@@melact.passes []]
val overridden : 'props -> overrides -> 'props

val cloneElementUntraced : element -> 'props -> element
[@@alert unsupported "melact: React.cloneElement fails on the native server: render the cloned elements on a Melange server or on the client"]

(** [unclonable element]: [element], where melact-ppx reports it given to a cloned label without being traced. *)
val unclonable : element -> element
[@@alert unclonable "melact: a component clones the elements given in this label, and melact-ppx cannot see this one written as JSX (a call's result, an element from an option, a list or another module), so React.cloneElement throws on it at run time: write it as JSX here, bind it with let or match in this function, or pass on a label of this component that its callers write as JSX"]

(** [unclonableArgument value]: [value], where melact-ppx reports it given to a function that may clone its elements. *)
val unclonableArgument : 'value -> 'value
[@@alert unclonable "melact: a function clones the elements given here, and melact-ppx cannot see that each of them was written as JSX where it could compile it clonable (some may come from a call's result, JavaScript or another module), so React.cloneElement may throw on them at run time: write them as JSX here, or pass on a label or an argument of this function"]

(** [unclonableModule ()], put before a module packed under a type that lacks the fact by which a function of it leaves
    elements it clones to its callers, which melact-ppx reports. *)
val unclonableModule : unit -> unit
[@@alert unclonable "melact: a function of this module leaves the elements it clones to its callers, by a [@melact.flows] or [@melact.cloned] fact the module type here lacks, so no caller through this type is checked and React.cloneElement may throw on what they give: copy the fact onto the value in the module type"]

val setDisplayName : ('props -> element) -> string -> unit
val displayName : ('props -> element) -> string option
val createContext : 'value -> 'value Context.t
val useContext : 'value Context.t -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useState :
  ('state, 'state -> 'state) Melact_server.Component.state Melact_server.Hook.key ->
  (unit -> 'state) ->
  'state * (('state -> 'state) -> unit)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useReducer :
  ('state, 'action) Melact_server.Component.state Melact_server.Hook.key ->
  ('state -> 'action -> 'state) ->
  'state ->
  'state * ('action -> unit)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useReducerWithMapState :
  ('state, 'action) Melact_server.Component.state Melact_server.Hook.key ->
  ('state -> 'action -> 'state) ->
  'initial ->
  ('initial -> 'state) ->
  'state * ('action -> unit)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** reason-react's hooks that give their functions uncurried. *)
module Uncurried : sig
  (** A function a hook gives, called with [f x [@u]]. *)
  type ('input, 'output) callback = ('input -> 'output[@u])

  val useState :
    ('state, 'state -> 'state) Melact_server.Component.state Melact_server.Hook.key ->
    (unit -> 'state) ->
    'state * (('state -> 'state) -> unit[@u])
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useReducer :
    ('state, 'action) Melact_server.Component.state Melact_server.Hook.key ->
    ('state -> 'action -> 'state) ->
    'state ->
    'state * ('action -> unit[@u])
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useReducerWithMapState :
    ('state, 'action) Melact_server.Component.state Melact_server.Hook.key ->
    ('state -> 'action -> 'state) ->
    'initial ->
    ('initial -> 'state) ->
    'state * ('action -> unit[@u])
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback :
    (unit, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key -> ('input -> 'output) -> ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback0 :
    (unit, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key -> ('input -> 'output) -> ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback1 :
    ('a array, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key ->
    ('input -> 'output) ->
    'a array ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback2 :
    ('a * 'b, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key ->
    ('input -> 'output) ->
    'a * 'b ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback3 :
    ('a * 'b * 'c, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback4 :
    ('a * 'b * 'c * 'd, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c * 'd ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback5 :
    ('a * 'b * 'c * 'd * 'e, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c * 'd * 'e ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback6 :
    ('a * 'b * 'c * 'd * 'e * 'f, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c * 'd * 'e * 'f ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback7 :
    ('a * 'b * 'c * 'd * 'e * 'f * 'g, ('input, 'output) callback) Melact_server.Component.memo Melact_server.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c * 'd * 'e * 'f * 'g ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
end

val useEffect :
  unit Melact_server.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect0 :
  unit Melact_server.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect1 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a array ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect2 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect3 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect4 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect5 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect6 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect7 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect :
  unit Melact_server.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect0 :
  unit Melact_server.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect1 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a array ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect2 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect3 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect4 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect5 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect6 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect7 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo : (unit, 'value) Melact_server.Component.memo Melact_server.Hook.key -> (unit -> 'value) -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useMemo0 : (unit, 'value) Melact_server.Component.memo Melact_server.Hook.key -> (unit -> 'value) -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo1 :
  ('a array, 'value) Melact_server.Component.memo Melact_server.Hook.key -> (unit -> 'value) -> 'a array -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo2 :
  ('a * 'b, 'value) Melact_server.Component.memo Melact_server.Hook.key -> (unit -> 'value) -> 'a * 'b -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo3 :
  ('a * 'b * 'c, 'value) Melact_server.Component.memo Melact_server.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo4 :
  ('a * 'b * 'c * 'd, 'value) Melact_server.Component.memo Melact_server.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo5 :
  ('a * 'b * 'c * 'd * 'e, 'value) Melact_server.Component.memo Melact_server.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo6 :
  ('a * 'b * 'c * 'd * 'e * 'f, 'value) Melact_server.Component.memo Melact_server.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo7 :
  ('a * 'b * 'c * 'd * 'e * 'f * 'g, 'value) Melact_server.Component.memo Melact_server.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback : (unit, 'fn) Melact_server.Component.memo Melact_server.Hook.key -> 'fn -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useCallback0 : (unit, 'fn) Melact_server.Component.memo Melact_server.Hook.key -> 'fn -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useCallback1 : ('a array, 'fn) Melact_server.Component.memo Melact_server.Hook.key -> 'fn -> 'a array -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useCallback2 : ('a * 'b, 'fn) Melact_server.Component.memo Melact_server.Hook.key -> 'fn -> 'a * 'b -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback3 :
  ('a * 'b * 'c, 'fn) Melact_server.Component.memo Melact_server.Hook.key -> 'fn -> 'a * 'b * 'c -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback4 :
  ('a * 'b * 'c * 'd, 'fn) Melact_server.Component.memo Melact_server.Hook.key -> 'fn -> 'a * 'b * 'c * 'd -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback5 :
  ('a * 'b * 'c * 'd * 'e, 'fn) Melact_server.Component.memo Melact_server.Hook.key ->
  'fn ->
  'a * 'b * 'c * 'd * 'e ->
  'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback6 :
  ('a * 'b * 'c * 'd * 'e * 'f, 'fn) Melact_server.Component.memo Melact_server.Hook.key ->
  'fn ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback7 :
  ('a * 'b * 'c * 'd * 'e * 'f * 'g, 'fn) Melact_server.Component.memo Melact_server.Hook.key ->
  'fn ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useRef : 'value ref Melact_server.Hook.key -> 'value -> 'value ref
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect :
  unit Melact_server.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect0 :
  unit Melact_server.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect1 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a array ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect2 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect3 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect4 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect5 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect6 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect7 :
  unit Melact_server.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** React's server needs a server snapshot: without one the render fails, as React's does. *)
val useSyncExternalStore :
  unit Melact_server.Hook.key ->
  subscribe:((unit -> unit) -> unit -> unit) ->
  getSnapshot:(unit -> 'snapshot) ->
  'snapshot
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** The server snapshot. *)
val useSyncExternalStoreWithServer :
  unit Melact_server.Hook.key ->
  subscribe:((unit -> unit) -> unit -> unit) ->
  getSnapshot:(unit -> 'snapshot) ->
  getServerSnapshot:(unit -> 'snapshot) ->
  'snapshot
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** The value itself, as on React's server. *)
val useDeferredValue : unit Melact_server.Hook.key -> 'a -> ?initialValue:'a -> 'a
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useDebugValue : 'value -> ?format:('value -> string) -> unit -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle0 :
  unit Melact_server.Hook.key ->
  'value ref option ->
  (unit -> 'value) ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle1 :
  unit Melact_server.Hook.key ->
  'value ref option ->
  (unit -> 'value) ->
  'a array ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle2 :
  unit Melact_server.Hook.key ->
  'value ref option ->
  (unit -> 'value) ->
  'a * 'b ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle3 :
  unit Melact_server.Hook.key ->
  'value ref option ->
  (unit -> 'value) ->
  'a * 'b * 'c ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle4 :
  unit Melact_server.Hook.key ->
  'value ref option ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle5 :
  unit Melact_server.Hook.key ->
  'value ref option ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle6 :
  unit Melact_server.Hook.key ->
  'value ref option ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle7 :
  unit Melact_server.Hook.key ->
  'value ref option ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** React's server id: [:R], the tree id of the component's position, for the second and later ids of
    a component [H] and their number, in base 32, and [:]. Hydration takes the same ids. *)
val useId : unit Melact_server.Hook.key -> unit -> string
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useTransition : unit -> bool * ((unit -> unit) -> unit)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val startTransition : (unit -> unit) -> unit
val forwardRef : ('props -> 'value ref option -> element) -> 'props component
val memo : 'props component -> 'props component
val memoCustomCompareProps : 'props component -> ('compared -> 'compared -> bool) -> 'props component

(** React's synthetic events, as reason-react declares them: typed on the server, never fired. *)
module Event : module type of struct
  include React_event
end
