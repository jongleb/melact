(** reason-react's [React] module for melact. Every hook that keeps state
    takes the key of its call site first; melact-ppx inserts it, so source
    code calls [React.useState init] exactly as with reason-react. *)

(** A piece of UI. *)
type element

external of_child : Melhole.View.child -> element = "%identity" [@@melact.passes [ 0 ]] [@@melact.flows [ (0, result) ]]
external to_child : element -> Melhole.View.child = "%identity" [@@melact.passes [ 0 ]] [@@melact.flows [ (0, result) ]]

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

(** A [callback] whose result comes later; reason-react's name for it. *)
type ('input, 'output) callbackAsync = 'input -> 'output Js.Promise.t

(** A component: a function of its props. *)
type 'props component = ('props, element) componentLike

external component : ('props, element) componentLike -> 'props component = "%identity"

(** A [[@react.component]]'s props: the element [makeProps] builds, typed by its labels ([< x : unit; y : unit option >]). *)
type 'labels props = Props of element [@@unboxed]

val called_with : 'labels props -> ('fields Js.t -> 'labels props) -> 'labels props

(** Props given as an object to a component loaded by [Js.import], which builds its own props from them once its code arrives. *)
external lazy_props : 'fields Js.t -> 'labels props = "%identity"

module Context : sig
  (** A value passed down to every component below its provider. *)
  type 'value t = Context of 'value Melact_runtime.Context.t [@@unboxed]

  external makeProps : value:'value -> children:element -> unit -> < value : 'value ; children : element > Js.t = ""
  [@@mel.obj]

  val provider : 'value t -> < value : 'value ; children : element > Js.t component
end

module Fragment : sig
  external makeProps : children:element -> ?key:string -> unit -> < children : element > Js.t = ""
  [@@mel.obj] [@@melact.flows [ (0, result) ]]

  val make : < children : element > Js.t component [@@melact.passes [ 0 ]] [@@melact.flows [ (0, result) ]]
end

module StrictMode : sig
  external makeProps : children:element -> ?key:string -> unit -> < children : element > Js.t = "" [@@mel.obj]

  val make : < children : element > Js.t component
end

module Suspense : sig
  external makeProps :
    ?children:element -> ?fallback:element -> ?key:string -> unit -> < children : element option ; fallback : element option > Js.t
    = ""
  [@@mel.obj]

  val make : < children : element option ; fallback : element option > Js.t component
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
  type 'value t = 'value ref [@@deprecated "Please use the type React.ref instead"]

  val current : 'value ref -> 'value
  val setCurrent : 'value ref -> 'value -> unit
end

val createRef : unit -> 'value Js.nullable ref
val isValidElement : element -> bool
val createElement : 'props component -> 'props -> element

(** [createElement] with children: a DOM element from [ReactDOM.stringToComponent] gets them as its
    children; a component gets the props it was given. *)
val createElementVariadic : 'props component -> 'props -> element array -> element

val jsx : 'props component -> 'props -> element
val jsxs : 'props component -> 'props -> element
val jsxKeyed : 'props component -> 'props -> ?key:string -> unit -> element
val jsxsKeyed : 'props component -> 'props -> ?key:string -> unit -> element

(** [keyed key element]: [element] under [key], as JSX writes [key=…]; a keyed fragment still answers as a fragment. *)
val keyed : string -> element -> element [@@melact.passes [ 1 ]] [@@melact.flows [ (1, result) ]]

(** [cloneElement element props]: [element] as its creation site would build it with [props] over its own, as
    React's; melact-ppx compiles the sites whose elements reach a clone so that they can be built again. *)
val cloneElement : element -> 'props -> element

(** Props a clone gives over an element's own. *)
type overrides

(** [clonable make]: the element [make] builds with no overrides, which [cloneElement] builds again with its props. *)
val clonable : (overrides -> element) -> element

(** [recording names make]: [make], a component's [makeProps], whose labels, named in order, a clonable element
    being built then shows as its [props], as React's elements do. *)
val recording : string array -> 'f -> 'f

(** [describing props children]: [props], which with [children] a clonable DOM element being built shows as its
    [props]. *)
val describing : 'props -> element array -> 'props

(** [overriding overrides name]: the prop a clone gives for [name], if it gives one. *)
val overriding : overrides -> string -> 'value option [@@melact.passes []]

(** [overriding_optional overrides name]: the prop a clone gives for an optional label [name], [None] for undefined. *)
val overriding_optional : overrides -> string -> 'value option option [@@melact.passes []]

(** [overridden props overrides]: a DOM element's props object with a clone's props over it. *)
val overridden : 'props -> overrides -> 'props

(** A clone of an element whose creation site melact-ppx could not see: it works only if that site was compiled clonable. *)
val cloneElementUntraced : element -> 'props -> element
[@@alert unsupported "melact: this element's creation site cannot be traced to here, so it may not be clonable: clone a prop that callers write inline as JSX (children, or another label) or a JSX literal of the same function, directly or through let, match, React.Children.only, map, mapWithIndex or toArray, with every branch traced"]
val setDisplayName : ('props -> element) -> string -> unit
val displayName : ('props -> element) -> string option
val createContext : 'value -> 'value Context.t
val useContext : 'value Context.t -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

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

(** The slot of a [useState] or [useReducer] call. *)
type ('state, 'action) state

(** The slot of a memo, with its dependencies and value. *)
type ('deps, 'value) memo

val useState :
  ('state, 'state -> 'state) state Melact_runtime.Hook.key ->
  (unit -> 'state) ->
  'state * (('state -> 'state) -> unit)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useReducer :
  ('state, 'action) state Melact_runtime.Hook.key ->
  ('state -> 'action -> 'state) ->
  'state ->
  'state * ('action -> unit)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useReducerWithMapState :
  ('state, 'action) state Melact_runtime.Hook.key ->
  ('state -> 'action -> 'state) ->
  'initial ->
  ('initial -> 'state) ->
  'state * ('action -> unit)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect :
  unit Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect0 :
  unit Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect1 :
  'a array Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a array ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect2 :
  ('a * 'b) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect3 :
  ('a * 'b * 'c) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect4 :
  ('a * 'b * 'c * 'd) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect5 :
  ('a * 'b * 'c * 'd * 'e) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect6 :
  ('a * 'b * 'c * 'd * 'e * 'f) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useEffect7 :
  ('a * 'b * 'c * 'd * 'e * 'f * 'g) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect :
  unit Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect0 :
  unit Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect1 :
  'a array Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a array ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect2 :
  ('a * 'b) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect3 :
  ('a * 'b * 'c) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect4 :
  ('a * 'b * 'c * 'd) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect5 :
  ('a * 'b * 'c * 'd * 'e) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect6 :
  ('a * 'b * 'c * 'd * 'e * 'f) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useLayoutEffect7 :
  ('a * 'b * 'c * 'd * 'e * 'f * 'g) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo : (unit, 'value) memo Melact_runtime.Hook.key -> (unit -> 'value) -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useMemo0 : (unit, 'value) memo Melact_runtime.Hook.key -> (unit -> 'value) -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo1 :
  ('a array, 'value) memo Melact_runtime.Hook.key -> (unit -> 'value) -> 'a array -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo2 :
  ('a * 'b, 'value) memo Melact_runtime.Hook.key -> (unit -> 'value) -> 'a * 'b -> 'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo3 :
  ('a * 'b * 'c, 'value) memo Melact_runtime.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo4 :
  ('a * 'b * 'c * 'd, 'value) memo Melact_runtime.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo5 :
  ('a * 'b * 'c * 'd * 'e, 'value) memo Melact_runtime.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo6 :
  ('a * 'b * 'c * 'd * 'e * 'f, 'value) memo Melact_runtime.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useMemo7 :
  ('a * 'b * 'c * 'd * 'e * 'f * 'g, 'value) memo Melact_runtime.Hook.key ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  'value
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback : (unit, 'fn) memo Melact_runtime.Hook.key -> 'fn -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useCallback0 : (unit, 'fn) memo Melact_runtime.Hook.key -> 'fn -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useCallback1 : ('a array, 'fn) memo Melact_runtime.Hook.key -> 'fn -> 'a array -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useCallback2 : ('a * 'b, 'fn) memo Melact_runtime.Hook.key -> 'fn -> 'a * 'b -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback3 :
  ('a * 'b * 'c, 'fn) memo Melact_runtime.Hook.key -> 'fn -> 'a * 'b * 'c -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback4 :
  ('a * 'b * 'c * 'd, 'fn) memo Melact_runtime.Hook.key -> 'fn -> 'a * 'b * 'c * 'd -> 'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback5 :
  ('a * 'b * 'c * 'd * 'e, 'fn) memo Melact_runtime.Hook.key ->
  'fn ->
  'a * 'b * 'c * 'd * 'e ->
  'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback6 :
  ('a * 'b * 'c * 'd * 'e * 'f, 'fn) memo Melact_runtime.Hook.key ->
  'fn ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useCallback7 :
  ('a * 'b * 'c * 'd * 'e * 'f * 'g, 'fn) memo Melact_runtime.Hook.key ->
  'fn ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  'fn
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useRef : 'value ref Melact_runtime.Hook.key -> 'value -> 'value ref
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect :
  unit Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect0 :
  unit Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key -> (unit -> (unit -> unit) option) -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect1 :
  'a array Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a array ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect2 :
  ('a * 'b) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect3 :
  ('a * 'b * 'c) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect4 :
  ('a * 'b * 'c * 'd) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect5 :
  ('a * 'b * 'c * 'd * 'e) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect6 :
  ('a * 'b * 'c * 'd * 'e * 'f) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useInsertionEffect7 :
  ('a * 'b * 'c * 'd * 'e * 'f * 'g) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  (unit -> (unit -> unit) option) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** The slot of a [useSyncExternalStore] call. *)
type 'snapshot store

val useSyncExternalStore :
  'snapshot store Melact_runtime.Hook.key ->
  subscribe:((unit -> unit) -> unit -> unit) ->
  getSnapshot:(unit -> 'snapshot) ->
  'snapshot
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** On the client the server snapshot is not read: Melact hydrates with the client's own snapshot
    and patches what differs. *)
val useSyncExternalStoreWithServer :
  'snapshot store Melact_runtime.Hook.key ->
  subscribe:((unit -> unit) -> unit -> unit) ->
  getSnapshot:(unit -> 'snapshot) ->
  getServerSnapshot:(unit -> 'snapshot) ->
  'snapshot
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** Melact renders without interruption, so the deferred value is the value itself. *)
(** A deferred value's cell. *)
type 'a deferred

val useDeferredValue : 'a deferred Melact_runtime.Hook.key -> 'a -> ?initialValue:'a -> 'a
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useDebugValue : 'value -> ?format:('value -> string) -> unit -> unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle0 :
  unit Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  'value ref Js.Nullable.t ->
  (unit -> 'value) ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle1 :
  'a array Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  'value ref Js.Nullable.t ->
  (unit -> 'value) ->
  'a array ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle2 :
  ('a * 'b) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  'value ref Js.Nullable.t ->
  (unit -> 'value) ->
  'a * 'b ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle3 :
  ('a * 'b * 'c) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  'value ref Js.Nullable.t ->
  (unit -> 'value) ->
  'a * 'b * 'c ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle4 :
  ('a * 'b * 'c * 'd) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  'value ref Js.Nullable.t ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle5 :
  ('a * 'b * 'c * 'd * 'e) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  'value ref Js.Nullable.t ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle6 :
  ('a * 'b * 'c * 'd * 'e * 'f) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  'value ref Js.Nullable.t ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e * 'f ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useImperativeHandle7 :
  ('a * 'b * 'c * 'd * 'e * 'f * 'g) Melact_runtime.Instance.effect_hook Melact_runtime.Hook.key ->
  'value ref Js.Nullable.t ->
  (unit -> 'value) ->
  'a * 'b * 'c * 'd * 'e * 'f * 'g ->
  unit
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useId : string Melact_runtime.Hook.key -> unit -> string
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
val useTransition : unit -> bool * ((unit -> unit) -> unit)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

val useTransitionAsync : unit -> bool * ((unit -> unit) -> unit Js.Promise.t)
[@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

(** reason-react's hooks that give their functions uncurried. *)
module Uncurried : sig
  (** A function a hook gives, called with [f x [@u]]. *)
  type ('input, 'output) callback = ('input -> 'output[@u])

  val useState :
    ('state, 'state -> 'state) state Melact_runtime.Hook.key ->
    (unit -> 'state) ->
    'state * (('state -> 'state) -> unit[@u])
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useReducer :
    ('state, 'action) state Melact_runtime.Hook.key ->
    ('state -> 'action -> 'state) ->
    'state ->
    'state * ('action -> unit[@u])
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useReducerWithMapState :
    ('state, 'action) state Melact_runtime.Hook.key ->
    ('state -> 'action -> 'state) ->
    'initial ->
    ('initial -> 'state) ->
    'state * ('action -> unit[@u])
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback :
    (unit, ('input, 'output) callback) memo Melact_runtime.Hook.key -> ('input -> 'output) -> ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback0 :
    (unit, ('input, 'output) callback) memo Melact_runtime.Hook.key -> ('input -> 'output) -> ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback1 :
    ('a array, ('input, 'output) callback) memo Melact_runtime.Hook.key ->
    ('input -> 'output) ->
    'a array ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback2 :
    ('a * 'b, ('input, 'output) callback) memo Melact_runtime.Hook.key ->
    ('input -> 'output) ->
    'a * 'b ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback3 :
    ('a * 'b * 'c, ('input, 'output) callback) memo Melact_runtime.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback4 :
    ('a * 'b * 'c * 'd, ('input, 'output) callback) memo Melact_runtime.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c * 'd ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback5 :
    ('a * 'b * 'c * 'd * 'e, ('input, 'output) callback) memo Melact_runtime.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c * 'd * 'e ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback6 :
    ('a * 'b * 'c * 'd * 'e * 'f, ('input, 'output) callback) memo Melact_runtime.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c * 'd * 'e * 'f ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  val useCallback7 :
    ('a * 'b * 'c * 'd * 'e * 'f * 'g, ('input, 'output) callback) memo Melact_runtime.Hook.key ->
    ('input -> 'output) ->
    'a * 'b * 'c * 'd * 'e * 'f * 'g ->
    ('input, 'output) callback
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
end

(** The slot of [Experimental.useTransitionAsync]. *)
type transitions

(** The slot of [Experimental.useOptimistic]. *)
type ('state, 'update) optimistic

(** The slot of [Experimental.useActionState]. *)
type ('state, 'data) action_state

(** React 19's APIs, as reason-react 0.17 declares them. *)
module Experimental : sig
  (** What [useActionState] gives for a form's action. *)
  type formAction

  (** A promise as an element: it suspends until the promise settles. *)
  val promise : element Js.Promise.t -> element

  (** React's [use] of a promise: its value once it has settled; until then the nearest Suspense
      boundary shows its fallback. *)
  val usePromise : 'value Js.Promise.t -> 'value

  val useContext : 'value Context.t -> 'value
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  (** [start] keeps [isPending] true until the promise its function returns settles; as in React 19,
      async actions are entangled, so every one stays pending until all of them have settled. *)
  val useTransitionAsync :
    transitions Melact_runtime.Hook.key -> unit -> bool * ((unit -> unit Js.Promise.t) -> unit Js.Promise.t)
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  (** The state with the updates made during async actions; they go when every running action has
      settled, as in React 19. *)
  val useOptimistic :
    ('state, 'update) optimistic Melact_runtime.Hook.key ->
    'state ->
    ('state -> 'update -> 'state) ->
    'state * ('update -> unit)
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]

  (** As reason-react declares it, the action returns nothing and [formAction] cannot be given to a
      [form]: the state stays the initial one. *)
  val useActionState :
    ('state, Js.FormData.t) action_state Melact_runtime.Hook.key ->
    ('state -> Js.FormData.t -> unit) ->
    'state ->
    ?permalink:bool ->
    unit ->
    'state * formAction * bool
  [@@alert hook "React calls hooks in the same order on every render: call them at the top level of a component, not in a branch, a loop or a callback"]
end

val startTransition : (unit -> unit) -> unit
val act : (unit -> unit) -> unit Js.Promise.t
val actAsync : (unit -> unit Js.Promise.t) -> unit Js.Promise.t
val forwardRef : ('props -> 'value ref Js.Nullable.t -> element) -> 'props component
val memo : 'props component -> 'props component
val memoCustomCompareProps : 'props component -> ('compared -> 'compared -> bool) -> 'props component

(** React's [lazy]: a component whose code [load] fetches, by a dynamic import ([Js.import M.make]), on its
    first render or [preloadLazy], then keeps; until it arrives the nearest Suspense boundary shows its fallback. *)
val lazy_ : (unit -> < default : 'props component > Js.t Js.Promise.t) -> 'props component

(** Fetches a lazy component's code before it renders (on hover, say); settles at once for any other component. *)
val preloadLazy : 'props component -> unit Js.Promise.t

(** React's synthetic events, as reason-react declares them; in Melact they are the native DOM events. *)
module Event : module type of struct
  include Melact_event
end
