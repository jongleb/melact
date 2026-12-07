type element = Element of Melhole_server.child [@@unboxed]

external of_child : Melhole_server.child -> element = "%identity"
external to_child : element -> Melhole_server.child = "%identity"

type 'value ref = { mutable current : 'value }
type ('props, 'return) componentLike = 'props -> 'return
type ('input, 'output) callback = 'input -> 'output
type ('input, 'output) callbackAsync = 'input -> 'output Js.Promise.t
type 'props component = ('props, element) componentLike

external component : ('props, element) componentLike -> 'props component = "%identity"

type 'labels props = Props of element [@@unboxed]

external lazy_props : 'fields Js.t -> 'labels props = "%identity"

module Context = struct
  type 'value t = Context of 'value Melact_server.Context.t [@@unboxed]

  external makeProps : value:'value -> children:element -> unit -> < value : 'value ; children : element > Js.t = ""
  [@@mel.obj]

  let provider (Context context) props =
    Element (Melact_server.Context.provide context props##value (to_child props##children))
end

let reason_react_is_also_in_this_build_remove_it () = ()
let null = Element Melhole_server.empty
let string text = Element (Melhole_server.text text)
let int number = Element (Melhole_server.text (string_of_int number))
let float number = Element (Melhole_server.text (Melhole_server.float number))
let array elements = Element (Melhole_server.array (Array.map to_child elements))
let list elements = array (Array.of_list elements)

module Fragment = struct
  external makeProps : children:element -> ?key:string -> unit -> < children : element > Js.t = "" [@@mel.obj]

  (* The children written as they are, in a new element that answers React's element fields as a fragment does: its
     [type] is the symbol every React engine registers as [Fragment], its [props.children] the children. Nothing,
     which is no object, is shown as an empty list. As React's, a clone of it is a fragment again: the props it is
     given stay on the fragment, [children] among them replacing its children, and none reaches the children; the
     children's own clone is not kept on it. *)
  let make props =
    ([%mel.raw
       {|function (children, nothing) {
          var fragment = function (kids, given) {
            var shown = kids !== null && typeof kids === "object" ? kids : nothing;
            var made = Object.assign({}, shown, { type: Symbol.for("react.fragment"), props: Object.assign({}, given, { children: kids }) });
            made.melactClone = {
              make: function (more) { return fragment(more.children !== undefined ? more.children : children, more); },
              given: given
            };
            return made;
          };
          return fragment(children, {});
        }|}]
      : element -> element -> element)
      props##children
      (of_child (Melhole_server.list []))
end

module StrictMode = struct
  external makeProps : children:element -> ?key:string -> unit -> < children : element > Js.t = "" [@@mel.obj]

  let make props = props##children
end

module Suspense = struct
  external makeProps :
    ?children:element -> ?fallback:element -> ?key:string -> unit -> < children : element option ; fallback : element option > Js.t
    = ""
  [@@mel.obj]

  let make props =
    Element
      (Melact_server.Suspense.boundary
         ~fallback:(to_child (Option.value ~default:null props##fallback))
         (to_child (Option.value ~default:null props##children)))
end

module Children = struct
  let elements element = List.map of_child (Melhole_server.items (to_child element))
  let map element apply = list (List.map apply (elements element))
  let mapWithIndex element apply = list (List.mapi (fun index item -> apply item index) (elements element))
  let forEach element visit = List.iter visit (elements element)
  let forEachWithIndex element visit = List.iteri (fun index item -> visit item index) (elements element)
  let count element = List.length (elements element)

  let only element =
    match elements element with
    | [ single ] -> single
    | [] | _ :: _ :: _ -> Js.Exn.raiseError "React.Children.only expected to receive a single element"

  let toArray element = Array.of_list (elements element)
end

module Ref = struct
  let current reference = reference.current
  let setCurrent reference value = reference.current <- value
end

let createRef () = { current = Js.Nullable.null }
let isValidElement _ = true
let createElement make props = make props
let createElementVariadic make props children = Melact_server.Variadic.with_children (Array.map to_child children) (fun () -> make props)
let jsx make props = make props
let jsxs make props = make props
let jsxKeyed make props ?key:_ () = make props
let jsxsKeyed make props ?key:_ () = make props

type overrides

(** The props the clonable element being built said it has, until [clone_with] puts them on it. *)
type described

let described : described = [%mel.raw "{ props: undefined }"]

let clone_with : described -> (overrides -> element) -> overrides -> element =
  [%mel.raw
    {|function (described, make, given) {
        described.props = undefined;
        var element = make(given);
        if (element !== null && typeof element === "object") {
          element.melactClone = { make: make, given: given };
          if (described.props !== undefined) element.props = Object.assign({}, described.props, given);
        }
        described.props = undefined;
        return element;
      }|}]

let clonable make = clone_with described make [%mel.raw "{}"]

let cloneElement element props =
  ([%mel.raw
     {|function (clone_with, described, element, props) {
        var clone = element !== null && typeof element === "object" ? element.melactClone : undefined;
        if (clone === undefined)
          throw new Error("melact: React.cloneElement got an element that was not written as JSX where melact-ppx could see it reach this clone; write it inline in the prop the component clones");
        return clone_with(described, clone.make, Object.assign({}, clone.given, props));
      }|}]
    : (described -> (overrides -> element) -> overrides -> element) -> described -> element -> 'props -> element)
    clone_with described element props

let recording names make =
  ([%mel.raw
     {|function (described, names, make) {
        var recorder = function () {
          var props = {};
          for (var at = 0; at < names.length; at++)
            if (names[at] !== "key" && arguments[at] !== undefined) props[names[at]] = arguments[at];
          var made = make.apply(undefined, arguments);
          described.props = props;
          return made;
        };
        Object.defineProperty(recorder, "length", { value: make.length });
        return recorder;
      }|}]
    : described -> string array -> 'f -> 'f)
    described names make

let describing props kids =
  ([%mel.raw
     {|function (described, props, kids) {
        var all = Object.assign({}, props);
        if (kids.length === 1) all.children = kids[0];
        else if (kids.length > 1) all.children = kids;
        described.props = all;
        return props;
      }|}]
    : described -> 'props -> element array -> 'props)
    described props kids

external entries : overrides -> 'value Js.Dict.t = "%identity"

let overriding overrides name = Js.Dict.get (entries overrides) name
let overriding_optional overrides name = Option.map Js.Undefined.toOption (Js.Dict.get (entries overrides) name)

let overridden : 'props -> overrides -> 'props = [%mel.raw {|function (props, overrides) { return Object.assign({}, props, overrides); }|}]
let cloneElementUntraced element props = cloneElement element props
let unclonable element = element
let unclonableArgument value = value
let unclonableModule () = ()

let setDisplayName _ _ = ()
let displayName _ = None
let createContext default = Context.Context (Melact_server.Context.make default)
let useContext (Context.Context context) = Melact_server.Context.read context
let useState key init = Melact_server.Component.state key (fun state update -> update state) init
let useReducer key reduce initial = Melact_server.Component.state key reduce (fun () -> initial)
let useReducerWithMapState key reduce initial map = Melact_server.Component.state key reduce (fun () -> map initial)
let useEffect _ _ = ()
let useEffect0 _ _ = ()
let useEffect1 _ _ _ = ()
let useEffect2 _ _ _ = ()
let useEffect3 _ _ _ = ()
let useEffect4 _ _ _ = ()
let useEffect5 _ _ _ = ()
let useEffect6 _ _ _ = ()
let useEffect7 _ _ _ = ()
let useLayoutEffect _ _ = ()
let useLayoutEffect0 _ _ = ()
let useLayoutEffect1 _ _ _ = ()
let useLayoutEffect2 _ _ _ = ()
let useLayoutEffect3 _ _ _ = ()
let useLayoutEffect4 _ _ _ = ()
let useLayoutEffect5 _ _ _ = ()
let useLayoutEffect6 _ _ _ = ()
let useLayoutEffect7 _ _ _ = ()
let useInsertionEffect _ _ = ()
let useInsertionEffect0 _ _ = ()
let useInsertionEffect1 _ _ _ = ()
let useInsertionEffect2 _ _ _ = ()
let useInsertionEffect3 _ _ _ = ()
let useInsertionEffect4 _ _ _ = ()
let useInsertionEffect5 _ _ _ = ()
let useInsertionEffect6 _ _ _ = ()
let useInsertionEffect7 _ _ _ = ()
let useMemo key compute = Melact_server.Component.memo key Melact_server.Deps.always () compute
let useMemo0 key compute = Melact_server.Component.memo key Melact_server.Deps.never () compute
let useMemo1 key compute deps = Melact_server.Component.memo key Melact_server.Deps.array deps compute
let useMemo2 key compute deps = Melact_server.Component.memo key Melact_server.Deps.two deps compute
let useMemo3 key compute deps = Melact_server.Component.memo key Melact_server.Deps.three deps compute
let useMemo4 key compute deps = Melact_server.Component.memo key Melact_server.Deps.four deps compute
let useMemo5 key compute deps = Melact_server.Component.memo key Melact_server.Deps.five deps compute
let useMemo6 key compute deps = Melact_server.Component.memo key Melact_server.Deps.six deps compute
let useMemo7 key compute deps = Melact_server.Component.memo key Melact_server.Deps.seven deps compute
let useCallback key fn = Melact_server.Component.memo key Melact_server.Deps.always () (fun () -> fn)
let useCallback0 key fn = Melact_server.Component.memo key Melact_server.Deps.never () (fun () -> fn)
let useCallback1 key fn deps = Melact_server.Component.memo key Melact_server.Deps.array deps (fun () -> fn)
let useCallback2 key fn deps = Melact_server.Component.memo key Melact_server.Deps.two deps (fun () -> fn)
let useCallback3 key fn deps = Melact_server.Component.memo key Melact_server.Deps.three deps (fun () -> fn)
let useCallback4 key fn deps = Melact_server.Component.memo key Melact_server.Deps.four deps (fun () -> fn)
let useCallback5 key fn deps = Melact_server.Component.memo key Melact_server.Deps.five deps (fun () -> fn)
let useCallback6 key fn deps = Melact_server.Component.memo key Melact_server.Deps.six deps (fun () -> fn)
let useCallback7 key fn deps = Melact_server.Component.memo key Melact_server.Deps.seven deps (fun () -> fn)
module Uncurried = struct
  type ('input, 'output) callback = ('input -> 'output[@u])

  let made fn () = fun [@u] input -> fn input

  let useState key init =
    let state, set = useState key init in
    (state, fun [@u] update -> set update)

  let useReducer key reduce initial =
    let state, send = useReducer key reduce initial in
    (state, fun [@u] action -> send action)

  let useReducerWithMapState key reduce initial map =
    let state, send = useReducerWithMapState key reduce initial map in
    (state, fun [@u] action -> send action)

  let useCallback key fn = Melact_server.Component.memo key Melact_server.Deps.always () (made fn)
  let useCallback0 key fn = Melact_server.Component.memo key Melact_server.Deps.never () (made fn)
  let useCallback1 key fn deps = Melact_server.Component.memo key Melact_server.Deps.array deps (made fn)
  let useCallback2 key fn deps = Melact_server.Component.memo key Melact_server.Deps.two deps (made fn)
  let useCallback3 key fn deps = Melact_server.Component.memo key Melact_server.Deps.three deps (made fn)
  let useCallback4 key fn deps = Melact_server.Component.memo key Melact_server.Deps.four deps (made fn)
  let useCallback5 key fn deps = Melact_server.Component.memo key Melact_server.Deps.five deps (made fn)
  let useCallback6 key fn deps = Melact_server.Component.memo key Melact_server.Deps.six deps (made fn)
  let useCallback7 key fn deps = Melact_server.Component.memo key Melact_server.Deps.seven deps (made fn)
end
let useRef key initial = Melact_server.Component.take (Melact_server.Component.current ()) key (fun () -> { current = initial })

let useSyncExternalStore _ ~subscribe:_ ~getSnapshot:_ =
  Js.Exn.raiseError
    "Missing getServerSnapshot, which is required for server-rendered content. Will revert to client rendering."

let useSyncExternalStoreWithServer _ ~subscribe:_ ~getSnapshot:_ ~getServerSnapshot = getServerSnapshot ()
let[@warning "-16"] useDeferredValue (_ : unit Melact_server.Hook.key) value ?initialValue:_ = value
let useDebugValue _ ?format:_ () = ()
let useImperativeHandle0 _ _ _ = ()
let useImperativeHandle1 _ _ _ _ = ()
let useImperativeHandle2 _ _ _ _ = ()
let useImperativeHandle3 _ _ _ _ = ()
let useImperativeHandle4 _ _ _ _ = ()
let useImperativeHandle5 _ _ _ _ = ()
let useImperativeHandle6 _ _ _ _ = ()
let useImperativeHandle7 _ _ _ _ = ()
let useId _ () = Melact_server.Component.id (Melact_server.Component.current ())
let startTransition run = run ()
let useTransition () = (false, startTransition)

let useTransitionAsync () =
  ( false,
    fun run ->
      run ();
      Js.Promise.resolve () )

module Experimental = struct
  type formAction

  external form_action : ('data -> unit) -> formAction = "%identity"

  let usePromise _ = Js.Exn.raiseError "melact: a promise cannot be waited for while rendering to a string"
  let promise child = Element (Melhole_server.element (fun writer -> Melhole_server.write writer (to_child (usePromise child))))
  let useContext context = useContext context
  let useTransitionAsync _ () = (false, fun run -> run ())
  let useOptimistic _ state _ = (state, ignore)
  let useActionState _ act initial ?permalink:_ () = (initial, form_action (fun data -> act initial data), false)
end

let act run =
  run ();
  Js.Promise.resolve ()

let actAsync run = run ()
let forwardRef render props = render props Js.Nullable.null
let memo component = component
let memoCustomCompareProps component _ = component

let lazy_ _ _ =
  Element
    (Melhole_server.element (fun _ ->
         Js.Exn.raiseError "melact: a lazy component renders on the client; the server writes its Suspense boundary's fallback"))

let preloadLazy _ = Js.Promise.resolve ()

module Event = struct
  include Melact_event
end
