# Changelog

## Unreleased

- `[@melact.engine island]` on a component external was a compile error, "is not a component: a hook runs in the
  component that calls it": the binder built its answer for a hook external as the `~none` of an `Option.fold`, which
  OCaml evaluates before it looks, and the island one raises. The two cases are now a `match`. `[@melact.engine compat]`
  built a value it then dropped, so no test saw it. `test/compat/bundle` binds recharts' `YAxis` with
  `[@melact.engine island]`. Mutant, caught: the hook answer evaluated first (the bundle's build fails).
- The may-analysis of clones did not end on a recursive abbreviation that the compiler expands into a new copy each
  time: it told a type it had entered by the node it expanded to, and in an environment with GADT equations
  `Ctype.expand_head` drops its cache of expansions, so a type that holds itself in a tuple was entered anew forever.
  The build hung on a component whose labels hold a recursive polymorphic variant of CSS lengths, written in a branch
  of a GADT match. An expanded abbreviation is now also told by its path and the nodes of its arguments,
  and seen again as a cycle. `test/team` gains `Dimensioned`, which gives `Sized` a recursive variant of `Calc` in
  such a branch. Mutant, caught: the abbreviation's key left out of the cycle test (the build of `test/team` does not
  end).
- The exact trace of clones did not read an `option`: the `None` the compiler gives an optional label left out, and
  the `Some` it wraps around one given as `~label`, were elements it could not see. A left-out label a component clones
  was then reported at `Location.none`, and the wrapper went around every expression of the file without a location
  (an expression another rewriter generates, `()`, the payload of an `[@alert]`), which failed to compile. A
  constructor of `Predef.path_option` now holds the elements of its argument, none for `None`. `test/team` gains `Omitted`, a
  component of another file that clones `?extra`, used with it left out and given. Mutant, caught: the rule off (the
  same three errors in `Main`). An option the exact trace cannot see, given to an optional label as `?label`, was
  wrapped in `React.unclonable`, whose argument is an element ("has type React.element option but an expression was
  expected of type React.element"): what is given to a cloned label is now opened when it is an option, the element
  of a `Some`, the one the compiler makes for `~label` included, checked as an element, nothing of a `None`, and only
  an option the scan cannot open is recorded as one and mapped through `React.unclonable`, whose alert reports it the
  same. `Unclonable` gains `<Omitted extra=?maybe>` and `<Omitted extra={Render.wrapped(<em />)}>` (five reports).
  Mutants, each caught: the option wrapped as an element, the compiler's `Some` taken as an opaque option (the two
  type errors, the second also in a downstream application).
- A custom hook a component defines in its body (`let useKind: type a. … = …`) had the hook alert turned back on at
  its own top level, as a callback: a binding named as a hook is now marked like the body of a component, its
  branches, loops and callbacks only. And a polymorphic function of the body used once, under `type a.`, `fun (type a)`
  or a binding annotated `'a.`, went into a cell, whose type had to be the rigid one out of its scope ("The type
  constructor a would escape its scope"): such a use now gets its own instance, as two uses did. `test/team` gains
  `LocalHook`. Mutants, each caught: the hook-named binding marked as before (alert `hook`), the rigid use not counted
  (the escape).
- A component a file exports by naming another's `make` and `makeProps` (`let makeProps = Default.makeProps`) lost the
  labels that `makeProps` clones: the name now carries `[@melact.cloned]` with them, as it carries a `[@melact.flows]`,
  and the may-analysis no longer puts unknown elements into a function of a structure bound to another, whose callers
  its fact or its type checks; it reported the name itself, and the wrapper's application made `makeProps` weakly
  polymorphic. `test/team` gains `Reexported`, mounted with JSX and given a helper's element in `Unclonable` (four
  reports). Mutants, each caught: the fact left off the name (three reports), unknown elements put into it as before
  (`Reexported` joins the files with `React.unclonableArgument`).
- A fact could not say that a function reads its argument out, so a `list` came back across a `.cmi`: a function of
  another file that reads its `children` with a child-flattening helper, which calls `React.Children.toArray`, had the
  fact `(0, result)`, and a caller that gives it a list `React.array` makes and clones what comes out was reported by
  `React.unclonableArgument`. A new fact source,
  `read N`, written `(read 0, result)`, says the result's elements are what was read out of argument N: every origin
  of it but `list`. `React.Children.toArray` carries `[@melact.flows [(read 0, result)]]` in all three interfaces,
  in place of `[@melact.passes [0]]`; the exact trace names `toArray` itself and follows elements through it as
  before. A function of the file whose result elements come from a read (it calls `toArray`, or a function whose fact
  reads) records `(read K, result)` for its own argument K, and `(K, result)` only where some path hands the argument
  on without reading; a caller that sees `(read N, result)` drops `list` from argument N and passes the rest on, and
  one that sees only `(N, result)` still passes the list on. `[@melact.passes]`, which the exact trace derives for a
  function returning `toArray x` and which follows elements, not the list around them, no longer replaces a
  `(read N, result)` with `(N, result)`, in the file or in the `.cmi`. What callers prove clonable of argument K holds
  of what is read out of it. This replaces the rule of the entry below, which took every function of type
  `element -> element array` with `(0, result)` for a read, a function returning `[| x |]` included; that test by type
  is gone. Such a function that also flattens fragments now records `[(items 0, result); (read 0, result)]`, and its
  caller is not reported. `test/team` `Opened` gains `Reading.items`, a function of another file that returns
  `toArray` of its labelled argument (`.cmi`: `(read 0, result)`), given `React.array` of a literal and cloned; `Unopened` gains a
  function of the file that returns its argument in an array, whose clone stays `cloneElementUntraced`. Mutant,
  caught: `read N` exported as `N` (`Opened` reports `Flattened.flatten` and `Reading.items`, and joins the files the
  `Untraced` test finds reported).

- The may-analysis copied a `list` origin through `React.Children.toArray`: its `[@melact.passes [0]]` makes every
  origin of the argument an element of the result, so a list `React.array` makes, read out by `toArray` and cloned
  element by element, was reported by `React.unclonableArgument`, though at run time `toArray` reads through the list
  and the clone gets its items. A list is a wrapper `React.Children` reads through, never an element a clone receives:
  a function whose type takes one `React.element` and returns an array of them, and whose fact or summary says the
  array's elements are argument 0's (`toArray`, and a function of that type summarized through it, such as a
  child-flattening helper), now carries every origin of its argument to its result but `list`. A function that
  returns an element (`of_child`, `to_child`, `React.Children.only`, `React.keyed`, `React.Fragment`) still passes the list on,
  and a list cloned with nothing reading it out stays unclonable. The rule follows the type and the fact, so a
  function of that type and fact that returns its argument in an array is taken to read it out too. `test/team`
  `Opened` (literals in `React.array`, read out by `toArray` and by `Flattened.flatten`, given to a function that
  clones each) and `Unopened` (the list cloned directly and through `Children.only`, both `cloneElementUntraced`).
  Mutants, each caught: `list` copied through `toArray` (`Opened` reported, and `Untraced`'s count of reports
  changes), `list` dropped on every `(0, result)` (`Unopened`'s clone through `Children.only` becomes plain). A
  caller is still reported by `React.unclonableArgument` when a function of another file reads the list out with such
  a helper but returns something of another type, such as a list of records holding the elements: its summary
  `(0, result)` does not say its argument was read out, so at the call the list reaches the result and the clone a
  function given that result makes.

- The may-analysis took the body of every JSX literal for the elements it contains, so `(items N)` of a host or
  component literal held the elements stored in its props and its children: a component literal's element props, a
  `div`'s child, a text element inside another component were taken for what a child-flattening helper yields and the
  clone reaches, and a caller giving such literals to a function that flattens and clones was reported when those
  values were unknown. `(items N)` is now what reading `props.children` yields for a fragment, as `React.Children` and
  a flatten read it: only a fragment literal (its `make` returns what `React.Fragment.make` makes, through
  `React.keyed`, `let`, a sequence or a lambda) contains its children; any other literal contains nothing, since
  `cloneElement` clones the element it is given and the elements in its props stay the same values. An element the
  analysis cannot see still contains unknown elements, and `<>…</>` compiled to `View.list` stays a list. `test/team`
  `Contents` (a host and a component literal holding what `Contained.opaque` returns, and a `React.Fragment` of a
  label, given to `Contained.titled`, which flattens and clones). Mutants, each caught: every literal's body taken as
  contained (`Contents` reports its host and component literals), no literal's (`Contents`' fragment child, `Hinted`,
  `Listing`, `Linked` and `Workspaces` throw). A caller that gives such a function a list `React.array` makes is still
  reported by `React.unclonableArgument`, now from a `list` origin alone, not `unknown`: the list (`(list, result)`,
  from `React.array`) reaches the clone through `React.Children.toArray`'s `[@melact.passes [0]]` and the
  `(0, result)` of the helpers that call it, though `toArray` reads through the list. Not fixed here: a host literal
  reported by `React.unclonableArgument` whose children melhole compiles to a template frame fails to build, since the report also wraps the frame type's `[@ocaml.warning "-34-69"]` payload at
  the same location (warning 47); `Contents` hit it before this change.

- A function of the file that returns JSX, called where a component of another file clones what it is given, had its
  literals compiled plain in a file that neither clones nor names a value whose fact clones: the untyped trace saw a
  call at the label, not the JSX inside the function, so the typed pass could only call them `unknown` and the caller
  was reported.
  Before the rewrite, the untyped pass now traces the whole file with the functions it binds earlier as sources (a
  module's by its path, a later binding shadowing an earlier one), follows a call of one into the literals it returns,
  and nominates those that reach a clone; it also follows a fragment into its items, which `React.Children` and code
  that flattens it read through it. The typed pass decides as before. A function whose result reaches no clone stays
  unnominated, and the file is not switched to nominating every literal. A function of another file is not followed:
  its `.cmi` fact says what it returns. `test/team` `Hinted` (a call given to `Flattened` directly and one inside a
  fragment, and a function rendered as is) and `test/ppx/nominated.t` (without `-typed`, where what is nominated stays
  clonable and shows). Mutants, each caught: nothing nominated inside functions of the file (`Hinted` throws and is
  reported), every literal of the file nominated (`nominated.t` shows the unreached function clonable; under `-typed`
  the typed pass makes it plain, so no compiled output can show it), fragment items not followed (`Hinted` is
  reported). A report from what a literal's props hold stays, as diagnosed below.

- The may-analysis took what a function puts into its parameters for elements that come out of it: a callback of a
  keyed-fragment list helper that gives a field of its record parameter to a component, which may put anything into
  what it is given, made what the callback returns `unknown`, and `(3, result)` carried it to the list. The elements that come out of a
  function are now the elements it returns. What it writes into what it is given has nodes of its own, which reach the
  arguments of a local call and the argument another module's function hands the callback where its fact or type
  moves elements from the callback into that argument, and never the result. `test/team` `Linked` (the callback gives
  the field to a component label), `Workspaces` (the same, through a function of the same file) and `Filled` (an
  array a local function and a `Belt.Option.forEach` callback fill by `push`). Mutants, each caught: writes counted
  among the elements returned (`Linked` and `Workspaces` report), writes lost in a lambda, at a local call or at a call
  of another module's function (`Filled` throws). Still reported: a caller where the only `unknown` that reaches the
  label is what a function of the same file returns, built from its own JSX, which the untyped pass does not nominate
  since the file neither clones nor calls a function whose fact clones (nominated now, see the entry above); and one
  where the `unknown` comes through a flattening function's `(items 0, result)` from what the caller's item literals
  hold in their props and children.

- From a downstream application: a keyed-fragment list helper fills an array with keyed fragments around the
  elements its callback makes, and its module nominates them (it clones elsewhere) without cloning them, so to another
  file they were `unknown` and its callers that clone the result, through a child-flattening helper, were reported.
  A fragment a file does not compile clonable (a literal whose `make` returns what `React.Fragment.make` makes, keyed
  by `React.keyed` or not) now stands in the file's facts for its children: such a helper records
  `[(null, result); (list, result); (0, 2); (0, 3); (1, result); (3, result)]`. Any other literal stays `unknown`. A
  binding whose body is a value, `let same = React.array`, carries that value's fact into its `.cmi`, and a function of
  the file calling it is summarized through it (a list helper that calls it records `(0, result)`). A label joins
  `[@melact.cloned]` only when its type is an element, an array, a list or an option of them, or a type variable, as
  the exact trace decides: a component's label of an abstract editor type, which the coarse model of a function let
  through a list helper's callback, made a caller's `React.unclonable` fail to typecheck. At run time a clone
  of a fragment is a fragment, as React's: `React.Fragment.make` no longer keeps its children's clone, and its own
  clone builds a fragment again, with the clone's `children` if given and every other prop on the fragment, none
  reaching the children. `test/team` `Unflattened`, `Listing`, `Same` and `Toggled`. Mutants, each caught: a
  fragment keeping its children's clone, a fragment exported as `unknown`, a value bound to a value without its fact or
  read by its type in its file, a label of any type cloned. Callers whose labels get an `unknown` origin are still
  reported (see the entry above), and so is a `React.unclonableArgument` from `unknown` and from `null` or `list`
  origins (such as the list a helper bound to `React.array` makes), which reach a clone through a flattening
  function's `(0, result)` and `(items 0, result)`.

- From a downstream application: a menu component unwraps fragments by `type` through a child-flattening helper and
  clones what is inside, but Melact's elements had no `type` or `props`, so a keyed fragment its file compiled clonable
  was cloned as itself and the props never reached the inner element. A fragment now answers React's fields:
  `React.Fragment.make` shows its children as a new element whose `type` is `Symbol.for("react.fragment")` (React's
  `Fragment`) and whose `props.children` are the children; keyed JSX on a component goes through
  the new `React.keyed`, which keeps a keyed fragment a fragment. No other element gets a field, and `cloneElement` is
  unchanged. The may-analysis reads an `external` getter of a `React.element` as a projection, from its type and the
  path `[@mel.get]` reads (kept as `[@melact.get [...]]` before melange-ppx encodes it): `type`, `key`, `ref` and
  `props` hold no element, `props.children` holds the elements the argument contains, a new fact source written
  `(items 0, result)` that reaches the `.cmi`. A literal its file compiles clonable stands in a fact for what it builds.
  Such a helper no longer needs `[@melact.passes [0]]`, which became false. `test/team` `Keyring` and
  `Unwrapped`; `Flattened` without its fact. Mutants, each caught: a fragment without `type`, a `props.children` getter
  read by its type.

- From a downstream application: a component makes its refs with `List.map` over a list of constant length, and the
  application builds with alerts as errors, so the `hook` alert stopped the build, and `-alert -hook` could not help,
  since the file turns the alert off and back on itself. `melact-ppx` now honours react-rules-of-hooks-ppx's
  `[@disable_order_of_hooks]`, which such code already carries: on an expression it leaves the alert off for what the
  expression holds, on a `let` for the bound value, on the `[@react.component]` binding for the whole body; the
  attribute stays for the other rewriter. A project that calls hooks there knowingly passes `-hook-order unchecked` to
  the rewriter instead. At run time a hook in a loop of constant length gets its own slot on every iteration; a count
  that changes at the end of the component used to pass unnoticed (new slots made, old ones left) and now fails the
  render, as in React ("called more hooks" or "fewer hooks than in its previous render"); a hook after such a loop
  already failed. `test/team` `Repeated`, built with `-alert ++hook`; `test/react/hooks_test.ml` for the counts;
  `test/ppx/jsx.t` for the attribute's places and the flag. Mutants, each caught: the count not checked, the attribute
  ignored on an expression, on a `let` or on the component, the flag ignored, the alert not turned off under the
  attribute. `docs/compiler.md` also writes down where `makeProps` is stricter than reason-react's `external`: an
  anonymous row in a prop's annotation stays tied to the component body (a caller that passes a tag the closed row
  `base` lacks compiles under reason-react only).

- From a downstream application: with a menu component's `children` cloned, every caller that gave it anything but JSX
  was reported, a fragment of literals or an element from an option-rendering helper included. An element given to a
  cloned label that the exact trace cannot see is no longer reported where the may-analysis finds it may come only
  from labels, parameters, literals, clones, `null` and lists of them (a new fact source, `list`, on `React.array`,
  `React.list` and `View.list`; a fact on `React.null` replaces its name). Facts on `of_child`, `to_child`,
  `View.with_key` and `React.Fragment` let a fragment that only keys an element pass it on. A function's parameter
  left to its callers could reach a caller that never sees the fact, through a module packed under a package type that
  lacks it (documentation pages packed as modules): such a packing is now reported,
  `React.unclonableModule (); (module M)` (alert `unclonable`). Two holes closed on the way: an array given to any
  function in a cloned label was checked element by element, so `wrap [| <em /> |]` passed (now only where the
  function's fact makes its result a list of them, as `React.array`); and a list whose children all had keys gave
  `React.Children` new wrappers with no clone, so `React.array` of keyed literals threw in the browser (`View.list`
  now keeps the children). `React.cloneElement` of an element that only keys another, as a keyed `React.Fragment`
  does, clones what it keys and keeps the key. Callers of such a menu are still reported where they give it the result
  of a keyed-fragment list helper, whose keyed fragments are literals of another file. `test/team` `Flattened`,
  `Optional.keyed`, `Unclonable`, `Untraced.Listed`, `Paged` and `Packed`; the stubs of `test/typed/laws` now give
  `React.null` its fact, as `React` does. Mutants, each caught: the acceptance dropped, a list unclonable in a label
  or clonable in a clone, each new fact dropped, a memoized element located by its cell, any call's array split, the
  package type's facts ignored or the packing not reported, no key cloned through.

- From a downstream application: a menu component folds its children, flattened by a child-flattening helper of
  another library, into a list of variants with `Array.reduce`, returns them in a tuple and clones each in another
  top-level function given to an index-keyed list helper; the exact trace saw none of it, so the clone was
  `cloneElementUntraced`, `children` was not in the fact and callers compiled plain literals. A second analysis over
  the typed tree now finds where elements may come from, by types and facts, for the clones the exact trace leaves
  untraced: through bindings, matches, tuples, variants, records, closures, arrays filled by `push`, functions of the
  file (summaries to a fixpoint), functions of other modules (`[@melact.flows [...]]` in their `.cmi`) and any other
  function by parametricity of its type. The labels, parameters and literals that may reach a clone are recorded and
  kept clonable; the clone is plain when nothing that may reach it is unknown or `null`, and untraced otherwise; a
  caller that gives a cloning function an element that may be unknown is reported by `React.unclonableArgument` (alert
  `unclonable`). `[@@melact.passes]` written on a binding or an `external` of an implementation is now kept, and
  honoured by both analyses; facts on `React.Children.*`, `React.array` and `Melact_runtime.Memo` describe them.
  `Framed.Partial`, from two labels, is now plain. That menu component compiles untouched, with
  `[@@melact.passes [0]]` on the child-flattening helper, whose fragment getter is unknown otherwise; its callers that
  give `children` from a call are reported. `test/team` `Shape`, `Across`, `Decorated`, `Pushed`, `Passed`, `Untraced`
  and `Hidden` against reason-react and on the compiled output; a law in `test/typed/laws` over random flows through
  variants, tuples, lists, `ref` cells and helpers, and one for a caller of the file. Mutants, each caught:
  constructions not followed, another module's fact not read, every type taken as parametric, a mutable value's nodes
  not joined, unknown taken for clonable, `[@melact.passes]` ignored, the caller's report dropped, the interface not
  consulted, no literal nominated beyond the trace, callers not scanned again, memo cells not seen through, a
  function's summary forgotten.

- From a downstream application: `M.useState(…)`, where `M` is a file of the application that includes React, was
  compiled without its key ("This expression should not be a function, the expected type is … Hook.key") unless the
  `dune` file of every library that calls it named it in `-hook-modules`. Where the compiler gives the load path (a
  staged rewriter), a hook reached through a module of another file is now keyed when its type in that file's `.cmi`
  takes a `Hook.key` first, as React's own do, and left as it is when it does not (a binding to npm's hook that keeps
  one key of its own). A module the file binds itself is not looked up, so its name cannot be taken for the file of
  that name. `-hook-modules` still makes a module's own bindings to npm's hooks take their callers' keys, and names
  the module for `pps` builds. `test/team`, now built without the flag: `Shadowed` calls `Shadow.useState` and
  `Shadow`'s own binding to `useEffect6`, and `Shadowing` binds a module named `Shadow` whose `useState` takes no key,
  below a component that calls the file's. Mutant caught: a module of the file looked up as the file of its name.

- From the team: `renderDefaultNull(opt, x => <Child />)` given to a cloned label was reported `unclonable`, as the
  helper returns what its callback returns, not an argument. A fact now also records `called 1`: a call is followed
  into the body of the function written at that position (one given by name is not, and stays reported). An element
  bound by `let` before it is given is derived as it would be given, `null` included, and a clone refuses such a
  binding when it can be `null`. `test/team` `Render` and `Unclonable`: a render helper, the same through another
  helper, from a `let`, and a render function given by name; the caller law gains render helpers and `let`-bound
  elements, the clone law a `let` before the clone. Mutants, each caught: the callback's body not followed, a
  function given by name followed, a parameter's call not recorded, an empty derivation taken as traced, `let`
  bindings derived without `null`, a `null` binding accepted by a clone; the untyped pass not nominating literals in
  callbacks is caught by `Unclonable`.

- From the team: `ReactDOM.domRef` was a variant (`Current | Callback`), so a JavaScript library bound on it
  (react-dnd's connectors, floating-ui's `useMergeRefs` and `refs.setFloating`) got `{TAG, _0}` instead of a ref:
  react-dnd took it for a DOM node and threw `addEventListener is not a function`, a merge set `current` on the
  wrapper. It is now abstract with React's representation, a ref object or a function, as in reason-react, so
  refs cross bindings in both directions unchanged; `Ref.domRef` and `Ref.callbackDomRef` are identities.
  `test/team` `Refs`: a connector that takes a ref object or a node and a merge of a ref object and a function,
  bound with `[@mel.module]`, against reason-react. The variant fails it.

- From the team: `<Wrapper> (renderIfTrue cond <Child />) </Wrapper>`, about 780 times, was reported `unclonable`,
  as `renderIfTrue` returns an argument from another module. The typed pass now derives, for every function of a
  structure, which arguments its result comes from and whether it can be `React.null`, and records it on the
  binding (`[@melact.passes [1; null]]`, in the `.cmi`); calls are followed into those arguments, from any file.
  With an `.rei`, the fact is written there by hand. `test/team` `Render` and `Unclonable`, `Hint` over
  `renderIfTrue` against reason-react; the caller and callee laws gain helpers. Mutants, each caught: facts not
  derived, not written to the `.cmi`, `null` of a fact taken as clonable in a clone.

- From the team: libraries that read a child's props before cloning it (`child.props.label`, `child.props.disabled`
  in a menu that keeps the focusable items). A JSX literal written in a label its component clones now carries
  React's `props`: a component literal its labels as the clone builds them (the call to `makeProps` goes through
  `React.recording`, an identity of its type, so labels keep their expected types) and a clone's other props, a
  DOM literal its DOM props and children (`React.describing`). The scans follow the functions that return some of
  their argument's elements (`Belt.Array.keep`, `Js.Array.filter`, `List.filter`, `slice`, `reverse`, `of_list`, …),
  and `->` pipes inside an element's derivation; the names they match were never found before, as the compiler
  writes `Stdlib__Array.get`, now read as `Stdlib.Array.get`. `test/team` `Picker`, against reason-react; the clone
  law shows the props of elements given and cloned. Mutants, each caught: props not recorded or described, a
  clone's other props dropped, subsets or pipes not followed.

- From the team: an element given to a label the callee clones, from somewhere melact-ppx cannot see as JSX (a
  call's result, `if` with a call in a branch, an element from an option or a list), threw only in the browser.
  The typed pass now checks every caller with the callee's `.cmi` fact: an element must come from the caller's
  own label, a literal, a clone's result or `React.null`, through `let`, `match` and `if`; any other is wrapped
  in `React.unclonable`, whose alert `unclonable` names each site at build time. `test/team` `Unclonable`: two
  reported, seven forms not; a law in `test/typed/laws` over random chains of those. Mutants, each caught.

- From the team: under `-foreign-engine island`, a `[@react.component] external` without `[@mel.module]` went to
  an island, though its JavaScript lives in the app's own module, whose `react` is melact.compat once coloured: a
  `%mel.raw` function component with `useState` crashed with melact.compat's hook called inside React 18's
  render, and a class ran on npm's React with melact.compat's `Component`. Such an external now stays on
  melact.compat; `[@melact.engine island]` still sends it to an island. `test/compat/bundle`: a `%mel.raw` class
  and a function with a hook, bundled with `esbuildColours`, clicked among the drags, against React 18. The
  reverted default fails it.

- Property laws for `React.cloneElement`. `test/clones`: random renders, each with random clone plans (props
  objects over the element's labels and DOM props, `undefined` and click handlers among them, clones of clones)
  and random own props, through every way an element reaches a clone (a label through `Array.fold_left`,
  forwarding, `Children.map`, `Children.only`, literals bound by `let` or written in the clone, a `switch` mixing
  a label and literals), against reason-react on React 18: the page and the handlers called after every render
  and click. `test/typed/laws`: random chains of `let`, `if`, `match` and `Children.only` over labels, literals
  and unknown calls, cloned directly or in a callback: a clone is traced exactly when every leaf is a label or a
  literal, and the untyped pass nominates every label the typed scan finds. What they found, fixed: elements built
  at run time (clones, `ReactDOM.createElement`, `domProps`) wrote `size="0"` where React writes nothing for
  `cols`, `rows`, `size`, `span` below 1, and `title="undefined"` for a prop given as `undefined` or `null`, on the
  client and the server; the untyped pass followed only `map`-like functions, so a clone in a callback of
  `fold_left` was a compile error at the call, and now follows any callback as the typed scan does; neither scan
  followed a `let` written inside an expression. Mutants, each caught: merge order reversed, host overrides
  ignored, a clone of a clone that forgets, `undefined` kept, `undefined` read as a value, the `size` rule
  dropped, branches of unknown origin ignored, `let` or `Children.only` or callbacks not followed.

- Fix, from the team: a component literal in a cloned label lost the label's expected type, so a constructor or
  record field found by that type (`<Hidden> <Section padding=NonAdaptive(…) /> </Hidden>`, the constructor not
  in scope) failed with `Unbound constructor`. Each label now reads a clone's prop through
  `match React.overriding overrides "label" with Some given -> given | None -> own`, whose branches are typed
  against the label; an optional label reads it through `React.overriding_optional`, which takes undefined for
  `None` as reason-react does. `test/team` `Gap`: constructors and fields found by type inside a cloning
  component, clones that set a variant label and an optional label the literal left out or set, and clones that
  give undefined to optional labels, one of them `option(option(string))`, against reason-react. Mutants caught:
  the own value under a polymorphic function, undefined read as a value for an optional label set or left out.

- `React.cloneElement` of an element written in the same function, from the team's build: a JSX literal bound by
  `let` and cloned, a prop rebound by a `match` whose other branch wraps it in a new element, both branches of a
  conditional, a literal written in the clone's argument. The untyped pass nominates every literal that may
  reach a clone; the typed scan of the whole file, components or not, keeps the clonable form for each one a
  traced clone reaches. A clone is traced only when every branch that can reach it is a label or a literal, so
  one with an element of unknown origin stays `cloneElementUntraced`. `test/team`: `Framed` click by click
  against reason-react, `Framed.Partial` compiled untraced. Mutants, each caught: branches of unknown origin
  ignored, literals always plain, no literal nominated.

- `React.cloneElement`, compiled. Under `-typed` the compiler follows, on the typed tree of each component,
  which labels reach a clone: directly, through `let` and `match`, `React.Children.only`, `toArray`, and any
  function that hands the elements to a callback (`Children.map`, `mapWithIndex`, `Array.mapi`, …), or by
  passing them to another component's cloned label. It records them on `makeProps` (`[@melact.cloned]`, in
  the `.cmi`). A caller's JSX literals in such a label compile so that a clone builds them again with its
  props over theirs (`React.clonable`): a DOM element from a props object, a component with every label its
  `makeProps` takes, including optional ones the literal left out, so a menu can inject `isFocused`. The
  untyped pass only nominates the calls; the typed pass decides each one from the fact, resolved through the
  file's opens and aliases, and makes a call it could not prepare a compile error. A clone it cannot trace
  gets the alert `unsupported`. `test/team`: `Hint` (a tooltip merging handlers and attributes into a DOM
  element), `HintCard` (forwarding), `Menu` (`Children.mapWithIndex`, labels the items left out), `Tabs` (a
  label other than children, `Children.only`, `toArray` with `Array.mapi`, literals in both branches of a
  conditional), click by click against reason-react. Mutants, each caught: the plain form always chosen,
  missing labels not added, overrides ignored, callbacks not followed.

- Two from the team's `cloneElement` question. Every function Melact cannot do and that raises at run
  time ("not supported": `React.cloneElement` on the client, the server and natively,
  `ReactDOMTestUtils.isElementOfType`) carries the alert `unsupported`, so one build lists every call
  site; a law in `test/team` holds every future one to it. Elements built at run time from a props object
  write the props React does not know either, as React 18 writes them, on the client and the server:
  `data-*`, `aria-*` (booleans as text), custom attributes; functions, `null`, `on*` names and invalid
  names are dropped, and a prop a later render leaves out is removed. They were all skipped.
  `docs/migration.md` shows what to write instead of `cloneElement`. Laws: `test/team` `Spread`
  against reason-react, `unsupported.test.mjs`. Mutants, each caught: unknown props skipped, not removed
  when gone, `data-*` booleans dropped, an alert taken off.

- Lazy components, the team's request. A binding to npm's `lazy` becomes `React.lazy_`, a boundary
  of the compiler: the route keeps its own instance, hooks and memo cells, its first render (or
  `React.preloadLazy`) starts the import once, and until the code arrives the nearest Suspense
  shows its fallback; on the server the boundary is left to the client. Under `-typed`,
  `Js.import(Route.make)` loads `Route.makeProps` and adapts it as a component passed as a value,
  and in a file that imports `Route` lazily a `Route.makeProps(…)` call is typed against it and
  compiled as a props object (`React.lazy_props`), so the route stays in its chunk (Melange also
  drops the static import of a module imported dynamically in the same file). `React.called_with`
  now returns the props, so the adapter is typed exactly as the component. Laws: `test/team` `Routes`
  against reason-react, `test/team/lazy.test.mjs`, and the builder-labels law now checks the labels'
  order, `key` included. Mutants, each caught: the import not kept, its status not tracked from the
  start, `Js.import` of `make` left alone.

- Two from the team's check of 292fcf2. A component written where a value goes is rebuilt through the
  labels its module's `makeProps` takes, read from the type checker's environment, not the labels of
  its props type: a module that presets another's props (`let make = Base.make; let makeProps =
  Base.makeProps(~color=Current)`) broke the second level of such a chain ("cannot be applied with
  label ~color"), a regression of 292fcf2. Under `-hook-modules Shadow`, a binding of npm's
  `useEffect6` in `Shadow` takes the key its callers in other files give, as they give one to every
  `Shadow.useEffect6` ("'a Melact_runtime.Hook.key but an expression was expected of type unit ->
  …"). `test/team` (now built with `-hook-modules Shadow`): `Preset` (two levels, in JSX and passed
  to a JavaScript function) and `Shadowed`, against reason-react; `test/typed/laws`: labels read from
  a generated `makeProps`, preset or not. Mutants, each caught: optional labels dropped from the
  rebuild, the binding keeping a key of its own.

- Components passed as values to JavaScript, from the team's recharts axis. A `[@react.component]`'s
  props are `< label : unit; … > React.props`, typed by its labels, instead of a type of its own, so
  components with the same labels are interchangeable across modules, as in reason-react: a branch
  may pick `Tick.doubled` or `Tick.default` (it was a type error). Under `-typed`, a compiled
  component written where a value goes becomes a function that also takes a JavaScript library's
  props object (`React.called_with`): recharts called `Tick.default` with its own props and got that
  object back as an element ("Objects are not valid as a React child"). The type stays, so wrappers
  over `'props React.component` keep compiling. On islands, a slot whose content is SVG is a `g` that
  takes its content when React attaches its ref: a tick rendering `<text>` was an empty `melact-slot`,
  which SVG does not render ("SVG slots", the gap left in Phase 1a). A binding to npm's `react` or
  `react-dom` that Melact cannot replace is a compile error, since a Melact app does not run npm's
  React; `[@@melact.npm]` keeps one on purpose, and `docs/migration.md` shows how to find such imports
  in libraries melact-ppx does not compile. `melhole.typed` views OCaml object types (`Object`).
  Laws: `test/team` `Axis` and `Tick` (a JavaScript function calls components, picked in branches, from
  arrays, of this file and another, with an optional label, beside `React.createElement` and JSX),
  against reason-react; `test/compat/ticks` (recharts 3 on islands under `-typed`, after random
  clicks, against reason-react on React 18); `test/typed/laws` (labels read back from generated props
  types; the component classifier on the new type); `test/ppx` (the error and `[@@melact.npm]`).
  Mutants, each caught: no adapter, adapting the argument of `React.createElement`, optional labels
  read as labelled, SVG slots as `melact-slot`.

- The team's next two. `React.createElement(make, {"url": …})`, which server-reason-react's ppx writes
  for `[@react.client.component]` (`make_client`), gives a component of the same file a props object:
  it becomes `make (makeProps ~url:obj##url ())`, with the component's labels ("< url : url > Js.t but
  expected make_props"). A local function annotated `type a.` or `'a.` in a component with hooks stays
  as written: the update graph put it in a memo cell without its annotation ("Unbound constructor
  Top5", or "less general" with the constructor qualified), and so did the cache of a component
  without an update graph; it is now made on every render, as a cell would make it monomorphic.
  `test/team`: `LocalGadt` (`fun` cases, `switch`, `'b.`, with and without an update graph) and
  `ClientLinks` (three `make_client`s in one file, one with hooks, one with an optional label),
  against reason-react. Mutants, each caught: the binding read as any other by the graph, cached
  without a graph, `createElement` with an object left alone.

- The team's next four from the whole-app build. `{j|… $name …|j}` strings are expanded by melact-ppx
  as melange.ppx expands them, before any pass reads them (`Interpolation`, in `melhole.compiler`):
  under plain `pps`, where melact-ppx can run first, a `{j|url("$path")|j}` attribute was a static
  template string, so `$path` was never substituted, and any pass that asked what such a string reads
  saw nothing. A row of a JSX list whose pattern is a record of another module (`({name, value}) =>
  …` over `array(Item.t)`) takes the item through `match`, so the record is typed from the array as
  under `Belt.Array.map` ("Unbound record field name"), in keyed and unkeyed lists. A component
  function carries `[@warning "-16"]`, as reason-react-ppx's does, so a local function with an
  optional argument followed only by labelled ones compiles as there. Laws: `test/interpolation`,
  against melange.ppx's own `String_interp` on generated strings (mutants, each caught: a backslash
  dropped, an uppercase name, `$(…)` unchecked, `.` not in a name, a trailing `$` accepted).
  `test/team`: `Interpolated`, `Rows` (with `Item`) and `Notify`, against reason-react; `test/ppx`:
  the attribute is a hole that reads `path`.

- The team's whole-app trial under `staged_pps … -typed` (60 libraries, `dropin/`): `melact`
  re-exports `melhole` and `melact.runtime`, which the code melact-ppx writes names, so a library
  that lists only `reason-react` or `melact` builds with `(implicit_transitive_deps false)`
  (`test/deps`). A component without props no longer breaks the parsetree under `staged_pps`
  ("Function without any value parameters"): its `melhole.inline` fact takes a last `()` (format
  version 2). `<img loading>` and `<iframe loading>` are props, as in reason-react's main. Under
  `-typed`, the right of `##` stays a field name when a local value has the same name (the
  generalization pass replaced it, "invalid ## syntax"), and so it does under `open React` and in
  the keyed-hook rewrite. `test/team`: `Bare` (no props, also in a nested module) and `Tooltip`
  (the team's file: `props##label` next to a local `label` in a component with `useContext`), against
  reason-react;
  `test/ppx`: `loading`, `##` through each of the three passes, and a component without props
  through `ocamlc -ppx`, which checks the parsetree (mutants, each caught: no `()`, no re-export, no
  `loading`, each `##` case removed). `docs/migration.md`: rebuild from source the opam packages that depend on reason-react.

- Under `staged_pps … -typed`, a function that calls a hook is a hook whatever its name: it gets a
  hook fact from its body, in the order of the file, through its modules and through `.cmi`s, so a
  chain `columns → defaultShape → fetchData` needs no rename (the team had renamed 115 functions in 47
  files). Every decision that read the `use…` spelling now reads the fact: whether a call may be
  cached by its arguments, whether a component calls hooks, the update graph's steps, a hook's own
  slots, and which local `let`s are definitions (`Scope.hook_call`, which a frontend overrides). A
  function whose hooks cannot be counted is marked `[@melhole.hook_uncounted]` and a component that
  calls it renders whole. A hook that reads the `current` of its own ref while it renders, as
  `Previous.whenChanged` does, now gets a fact too (format version 4, with `` `Read ``): a component
  that calls it reads the page and keeps an update graph in which the hook's result is made again on
  every render. Without `-typed` the `use…` rule and its error stay. Laws in `test/graph`: a hook
  known only by its fact counts in the render, the update graph and a hook's fact, only as the value
  of a let; an uncounted one stops both; one that reads the page makes the component read it and what
  reads its result run on every render (mutants, each caught: the fact ignored for a plain name, an
  uncounted hook taken as a function, the page ignored in the render, the graph or the fact, a call
  inside an expression let through by the graph or the fact). `test/ppx`: the chain and an uncounted
  hook under `-typed`. `test/team`: `Previous.whenChanged` in `Modal`, and `Leaf.value →
  Middle.value → Chained` across two `.cmi`s, against reason-react (mutant: `Scope` without facts,
  where the runtime fails with "hooks can only be called while a component renders").

- `-melact-explain`: melact-ppx tells, for every component and custom hook, what it compiled it to
  and why, at the place that decided it, in the compiler's format: `Component.pure` or
  `Component.make` with the first read of the world, write, hook without a fact or construct it does
  not read; an update graph of so many steps, or none with the hook, value or count of sources that
  stopped it; a hook fact with its slots, or none and why. Laws: `test/graph` checks that the reason a
  render reads the world points at a read or write of the world, an unknown hook or an unread
  construct, never at what is around it (mutant: the whole body's place); `test/ppx` shows each kind
  of message.

- A function that calls a hook but is not named `use…` is a compile error at its first hook call,
  with the name to rename it to: its call was cached by its arguments like a plain function's, so its
  hooks were skipped on some renders and the runtime failed with "hooks were called in a different
  order than in the previous render" (the team's `whenChanged`). Components, the props builders and
  npm hook wrappers melact-ppx makes, and values named with a leading `_` are exempt. Laws:
  `test/ppx` shows the error at the top level, in a module and for `userName`, and that a component,
  a hook, a plain function and an unused value compile (mutants: without the exemptions, the
  components of `test/ppx` and the npm hooks of `test/dual` fail to build); `test/team` runs the
  renamed `useWhenChanged` against reason-react (`WhenChanged.re`).

- A closure a custom hook only calls after the render no longer makes the component whole. A hook's
  fact now also lists the arguments it calls only in an effect, a callback, a reducer or a handler, or
  hands only to such an argument of another hook (`[@melhole.hook (3, slots, [label…], [argument…])]`;
  facts of version 2 are read as none), and a component that passes a function there does not read its
  body as run while it renders: the team's fetches, `Remote.use1(deps => Other.request() ++ deps[0],
  …)`, stay pure though they call a getter with `()`. Laws in `test/graph`: a render reads the world
  exactly when such a body would not run (mutants: the fact ignored, every argument taken as later,
  labels numbered as positions); a hook's later arguments are exactly those every use of which is
  later (mutants: a parameter handed on taken as called, a handler, an effect or another hook's later
  argument taken as now); `test/team` (`RemoteRequest.re`: two pure, one whose hook calls the closure
  while it renders whole; mutant: the fact ignored).

- Fixed: since the warning 4 fix, a hole that read many props compiled in time exponential in their
  number, as its guard was an or-pattern with one alternative per prop and OCaml checks such a match
  for exhaustiveness by trying their combinations (the team's `wide-guard`: 22 s at 24 props, more
  than a minute at 28, no end at 34). The guard is now `c0 == Changed || c1 == Changed || …`, which
  warning 4 has nothing to say about; 37 of the 39 bundles of `test/ratchet/sizes.json` shrink by 70
  to 226 bytes. Law: `test/team` builds a component whose attribute, title and text each read 30
  props (`Wide.re`; mutant: the or-pattern, whose build had not ended after 90 s).

- The update graph reads hooks under `open React`. A local open (`React.( … )`, or `open React;`
  in a Reason block) is pushed down through `let`, sequences, applications, tuples, arrays,
  constructors and `if` to the expressions that read React's names, which keep it, so the hooks
  between get their full path; where a binding under the open names a value, type, label, module or
  class of React's, the open stays where it is. Under a file-wide `open React` a bare hook that no
  local binding hides is React's, as the keys already took it. React's names come from the three
  `react.mli` at build time. Laws: `test/react_open` runs `React.(e)` and its rewrite in the OCaml
  toplevel on random expressions where React's names and others shadow each other, and asks for the
  same string (mutants: a binding of React's name pushed through, the open dropped, a name left
  unqualified, binders, labels, types or module heads not read, each caught); `test/ppx` shows the
  facts and the open that stays; `test/dual` runs the uncurried component also written under
  `let open React`.

- The update graph reads `React.Uncurried.useState`, `useReducer`, `useReducerWithMapState` and
  `useCallback` to `useCallback7` as it reads their curried twins: their state is a cell whose
  setter never changes, a callback is remembered by its dependencies, the steps and the view a change
  does not reach are skipped, and a custom hook that calls them gets a hook fact. Under a local
  `open React` they are keyed but not read, as the curried ones. Laws: the uncurried component of
  `test/dual` now runs on the graph, with an effect that checks on every render that the setters are
  the ones kept (mutant: a fresh setter per render, which the graph alone would hide); `test/ppx`
  shows the fact of a custom hook (mutant: the graph without the uncurried names).

- `ReactDOM.keyGet`, `classNameGet`, `type_Get`, `methodGet` and the other readers of `domProps`
  that reason-react derives with `getSet`: one per prop, each an external that reads the key the
  constructor wrote, so they cost nothing until called. On the client and Melact's server under
  Melange; the native server keeps its props as a list and has none yet. Laws: `test/api` types all
  502 against reason-react's `.rei` (mutant: a reader left out); `test/dual` builds random props on
  reason-react and on Melact and reads every one back as given, `None` where none was given
  (mutant: a reader reading another key).

- Fixed: under `-typed`, melact-ppx classified a type by unfolding it as a tree, so a type made of
  levels that each hold the one below twice took time exponential in its depth (the team's
  `E_shared_types.re`: 9.5 s at 24 levels, 36 s at 26, no end at 28), and a type that holds itself
  only through abbreviations (a recursive polymorphic variant, a recursive `Js.t` object, an
  `as 's` row) overflowed the stack. `Mutability.classify` now meets a named type before expanding
  it, expands an abbreviation one step at a time, remembers what it found for each name and
  arguments and for each type node, and takes a type it is already inside as a cycle. Laws in
  `test/typed/laws`: chains of 40 to 60 shared levels through tuples, polymorphic variants, `Js.t`
  objects and a parameterized abbreviation are classified within 10 seconds as their leaf says (they
  take 0.1 s together; the old classifier timed out); generated declarations now include
  abbreviations that hold themselves through a polymorphic variant or an object and unnamed `as 's`
  objects and variants (the old classifier overflowed); an abbreviation nested in itself (`int id
  id`) stays as transparent as alone (mutant: treating it as a nominal type found again). Team
  repros in `test/team`: `Shared.re` (32 shared levels; the old build ran past 90 s) and `Looping.re`
  (state, a switch on a recursive polymorphic variant returning a pair, lets that rebind it and a
  recursive `Js.t` object, passed down as props; the old build overflowed the stack).

- `React.Uncurried`: reason-react's `useState`, `useReducer`, `useReducerWithMapState` and
  `useCallback` to `useCallback7` that give their functions uncurried (`setCount(. f)` in Reason,
  `setCount f [@u]` in OCaml), on the client, Melact's server under Melange and natively. The setters
  are the state slot's own dispatch, kept for the component's life; a callback is remade only when
  its dependencies change. melact-ppx keys `React.Uncurried.x` and, under `open React`,
  `Uncurried.x`. Laws: `test/api` types them against reason-react's `.rei`; `test/dual` runs one
  component on reason-react and on Melact through random batches of updates, with the page, setters
  that never re-run an effect, and a callback effect that runs exactly when its dependency changed
  (mutants: a fresh setter per render, a callback remade on every render, a callback never remade);
  `test/mserver` renders them in random pages on React 18 and both of Melact's servers.

- Law: Melact's `React`, `ReactDOM`, `ReactDOMServer`, `ReactDOMTestUtils`, `ReasonReactErrorBoundary`
  and `ReasonReactRouter` match reason-react 0.17's interfaces. `test/api` turns each installed `.rei`
  into a signature that Melact's module must satisfy and a call of every value with its upstream type
  (externals become values, `[@react.component]` becomes `makeProps` and the component), so a missing
  or retyped name stops the build. Known gaps are listed with a reason in `test/api/gaps`:
  `jsxFragment`, `Experimental.useActionState` (Melact's takes a trailing unit), and `domProps` is
  abstract (its constructor and readers are checked). Closed by the law:
  `React.Ref.t` (deprecated, as upstream), `ReactDOM.Style._dictToStyle` and `unsafeAddStyle`,
  `ReactDOM.domProps ?method` as in reason-react (`?\#method` in OCaml, was `?method_`), and
  `Simulate.changeWithValue` and `changeWithChecked` are no longer deprecated, as upstream.

- `dropin/`: Melact under the names `reason-react` and `reason-react-ppx`, for builds whose opam
  dependencies require reason-react (melange-recharts, melange-react-intl, …), which until now brought
  reason-react's `React` next to Melact's and stopped the build. Pinned in place of reason-react
  (`opam pin add --subpath dropin reason-react …`) or copied into a dune workspace, it switches the
  whole build with no `dune` file changed: `(libraries reason-react)` gets Melact and melact.compat,
  `(pps reason-react-ppx)` runs melact-ppx, and `-- -typed` under `staged_pps` reaches it too. Law:
  `compat/run.sh` builds reason-react's demo and an app over an opam-style library in a workspace
  where `dropin/` shadows the installed reason-react, checks that nothing imports npm's React and that
  the typed copy reads the library's hook fact, and compares the DOM with React's (37 and 2 × 605
  steps); without `dropin/` the import check fails.

- Law: tiptap as the team binds it (`EditorContent` in toolkit's `Tiptap.re`, `useEditor` in the
  widget's file) works with islands: the view on an island, `useEditor` on melact.compat, the editor
  shared, the same DOM as reason-react on React 18 after random commands; `@tiptap/react` is bundled
  twice. React node views or `BubbleMenu` would need `[@melact.engine compat]` on `EditorContent`.
  `test/compat/tiptap.test.mjs`, with `@tiptap/react` 2.1.13 (the team's version) as a dev dependency.

- A read of the world in the argument of `useState` or `useRef`, or in a reducer's initial state, no
  longer makes a render impure: only the first render keeps that value, so skipping a later render
  loses nothing. `React.useRef(Fetch.AbortController.make())` in toolkit's
  `UseRemoteData.WithAbort.use` was the only thing keeping it from a fact; it gets
  `(2, 6, "useMemo")` and `WithAbort.use0` to `use7` take 7 slots. Writes there (an outer ref, a
  field, a method call, an unknown hook) still make it impure. Laws: `test/graph` (a third timing,
  only the first render, with reads and writes apart; five mutants), `test/team` (`Remote.re` keeps a
  ref made by a call on every render).

- A local name for a hook counts as that hook in a custom hook's fact: an effect hook chosen by a flag
  (`let useEffect3 = useLayoutEffect ? React.useLayoutEffect3 : React.useEffect3`, the shape of
  toolkit's `UseRemoteData.use`), when every branch takes the same slots, or a new name for a hook
  parameter. With it `UseRemoteData.use` gets `(2, 4, "useMemo")` and `use0` to `use7` take 5 slots,
  so components calling them keep their update graph. Fix: a `let` shadowing a hook parameter with a
  function of its own was still counted as the parameter. Laws: `test/ppx/typed.t` (`chosen.ml`:
  `if` and `match` choices, uneven branches, a shadowed and a renamed parameter), `test/team`
  (`Remote.re` picks its effect by a flag).

- Custom hooks that take a hook as a parameter, or read a flag named like a hook, get their fact,
  so components calling them keep their update graph instead of rendering whole: toolkit's
  `UseRemoteData.use1` (`use(~useMemo=React.useMemo1, ~useLayoutEffect?, …)`) and every component
  calling it. The fact (now version 2, `[@melhole.hook (2, slots, label…)]`) names the labels whose
  hooks the body calls, and a caller adds the slots of the hook it passes. A hook-named value the body
  only reads leaves the fact to `-typed`, which gives it when the value's type is not a function.
  Laws: `test/ppx/typed.t` (a hook parameter, React's hook passed for it, a `bool` flag, a function
  flag, a component in another file, with and without `-typed`, npm's `useMemo` bound in a third file
  and passed as `~useMemo=Rr.useMemo8`), `test/team` (`Remote.re`,
  `RemoteView.re`, with a state cell after the hook so a wrong slot count shows).

- One rule names hooks everywhere in melact-ppx (`Hook_name`): `use`, or `use` followed by anything
  but a lowercase letter. Two places used a looser one: a call such as `user(v)` or
  `userFromEmail(v)` was taken to only read its arguments, so a `let` built from it could be kept
  from an earlier render although `user` may change `v`; and an npm package with an external named
  `userAgent` went to melact.compat as if it bound a hook. A top-level `let use = …` that calls
  hooks now gets its hook fact like any other custom hook. Laws: `Hook_name` in `test/laws`
  (QCheck against the rule), `test/ppx/frozen.t` (`user v`, `useless v`, `use_custom v`).

- Fix: with warning 4 (fragile match) as an error (`-w +4 -warn-error +4`), every component with a
  dynamic attribute failed to compile, as the guard Melact writes ended in `| _ ->`; the guard now
  names `Changed` at each position, and its JavaScript is the same. Law: `test/team` built with
  warning 4 as an error (`Fragile.re`).
- `ReactDOM.style`, `React.callback` and `React.callbackAsync`, reason-react's names for
  `ReactDOM.Style.t` and a hook's function types, so bindings typed `~activeStyle: ReactDOM.style=?`
  compile. Law: `test/team` (`Styled.re`).

- Islands' esbuild plugin bundles once a module that reaches no React (`@popperjs/core`, `clsx`,
  lodash), even when the app and an island both import it, as npm bundles it: one copy, one module
  state, the same objects on both sides. `duplicates()` lists only modules that reach React. The
  plugin learns which modules reach React from one more bundling, without writing, before each
  build. Law: `test/compat/bundle.test.mjs` (`palette.js`, read by the app and by an island through
  an index file).

- Fix: top-level JSX inside a local open of another file's module (`TosT.(<a href={f("x")}> … </a>)`)
  used that module's lifted template of the same number: a type error (`Dom.element` against
  `Hole.content`) or, when the shapes matched, the other file's DOM. A lifted value that code inside
  a local open reads is named after its file as well. Law: `test/team` (`TosT.re`, `TosUsat.re`).
- `React.memoCustomCompareProps` takes a comparator over reason-react's props object (`prev##id ==
  next##id`); Melact does not call it, as each prop is compared with `===` already. Law: `test/team`
  (`Compared.re`).

- Islands: components bound in another file, listed among a bound component's children
  (`<Recharts.LineChart><Recharts.XAxis /><Recharts.Line /></Recharts.LineChart>`), are one React tree
  with it, not an island each, so libraries that read their children (recharts 2) see them; React no
  longer warns of children without keys on islands; Melact effects in two slots of one island run in
  React's tree order when a library portals one of them. Law: `test/compat/charts_apart.test.mjs`
  (recharts bound in `recharts.mlx`, one island per chart, no key warnings). The mixed law picks its
  clicks in the portal layer by class and title, as the order there is relaxed.

- Fix (regression of the last fix): an annotated pattern that is not a variable, as
  `let {name, count}: Ctx.value = Ctx.current` in a component with hooks, lost its annotation, so its
  fields were unbound; such a pattern keeps the annotation and the value gets it too.
- Fix: in a component whose lets go through the update graph or a cache cell, `let color: Color.t =
  if (active) {Selected} else {Default}` lost its annotation, so `Selected` was unbound; the annotation
  of a let now travels with its value (`let color = (… : Color.t)`), as OCaml reads it.
- Fix: a `.rei` declaring `[@react.component] let make` now gives `make` as a value, as reason-react
  does, so the `.re` can rebind it (`let make = React.memo(make)`); signatures written inside an
  implementation (recursive components) keep `make` a primitive. Law: `test/team`, both repros in
  Reason built with Melact (staged, `-typed`) and reason-react.
- `[@melact.engine compat]` or `[@melact.engine island]` on a component external picks its engine,
  for components bound apart from their package's hooks; a hook marked `island` is a compile error.
  The mixed bundle now also binds its `DndProvider` apart and reads `useDragLayer`, and
  `test/compat/bundle/browser.mjs` runs it in Chromium with react-dnd's HTML5 backend and real mouse
  drags against React 18.
- Islands and melact.compat in one app: under `-foreign-engine island`, the components of a package
  whose hooks the same file binds stay on melact.compat with them, and the others go to islands,
  imported as `melact-island:<package>`. melact.island's esbuild plugin (`plugin.mjs`) gives each
  module the React it needs and lists modules bundled twice. Law: recharts on an island and react-dnd
  from OCaml components on melact.compat in one esbuild bundle against React 18
  (`test/compat/bundle.test.mjs`).
- Fix: an effect whose component rendered twice before the commit's effects ran (by its own state,
  then by its parent's new props) ran twice after one cleanup, leaking what it subscribed to. Each
  effect now runs once per commit, its latest version, as under React (about 36 to 48 gzip bytes).
  Found by a new law: react-dnd's `useDrag` and `useDrop` from OCaml components on melact.compat
  against React 18 (`test/compat/dnd.test.mjs`).
- recharts runs on islands, under a law against React 18 (`test/compat/charts.test.mjs`). In a bound
  component's children melact-ppx follows `match` and `if`, and turns `React.array`, `React.list` and
  `React.null` into React children, so chart series built in OCaml stay React elements; a keyed mount
  passed in keeps its key.
- Islands of npm's React, `melact.island`: with `-foreign-engine island`, a `[@react.component]
  external` to a component of a JavaScript React library renders on npm's React 18, in an island of
  one shared root, and renders again only when a prop changes. Melact content passed to it lives in
  slots that Melact patches without waking React; events, context and effects cross islands as in
  one React tree, under the laws of `test/compat` against React 18, with one documented difference:
  how an island's effects interleave with Melact's. `Instance.before_layout`, `captured`,
  `queue_captured`, `writer` and `owning` are new; the hook before the layout phase costs every Melact
  app about 30 to 55 gzip bytes.
- Melact's delegated walk can run in segments: `Events.segment` runs the handlers from where the last
  segment stopped up to a slot and makes the document's walk resume there, so that islands of real
  React can interleave Melact's handlers with React's propagation. It costs every app two property
  reads in the walk, 44 to 71 gzip bytes; apps that never call it carry no more of it.
- With `-typed`, an unqualified `Array.map`, `Array.mapi` or `List.map` whose two arguments are names
  or fields, such as `Array.map(renderRow, items)` with `renderRow` from props, is a keyed loop: the
  type of the call tells which argument is the row, Stdlib's order or a project's `Array` that takes
  the collection first. A `mapi` over `int` items, whose index and item types agree, stays as written.
  The loop not taken leaves no definition in the output.
- With `-typed`, a cheap `let` of a component typed `Immediate` (`tick * 2`, `"field-" ^ name`,
  `match selection with Selected id when id = event.id -> Highlighted | … -> Plain`) has no cache
  cell, as React Compiler does not memoize primitives: it is computed on every render, which costs
  less than looking the cell up. A structural comparison counts as cheap only between values typed
  `Immediate`; folds, filters and other calls keep their cells. The cells left are numbered without
  gaps. Over bench/classics 16 of 402 cells go, one of them in every row of the event table and the
  file tree.
- The staged, typed stanza is the default: `docs/migration.md`, the README and Meltea's README
  recommend `(staged_pps melange.ppx melact-ppx -- -typed)` (and the same for `meltea-ppx`), still
  two lines of dune; plain `pps` keeps working with fewer optimizations. Every benchmark app, the 30
  apps and 18 repros of bench/classics, the SSR, resume and prerendered pairs (server sides too),
  the examples and the ratchet's programs build that way; the test suites stay on `pps`, and
  `compat/run.sh` builds the reason-react apps with the new stanza plus one TodoMVC under `pps`.
  Nothing in that corpus uses another module's component in a row or another module's custom hook,
  so the bundles and the ratchet's counters are unchanged (bench/meltea is 11 bytes smaller); a
  clean build of those trees took 189 s against 178 s (medians of four, on a loaded machine).
  `bench/meltea` keeps its rows in an array copied on every change and turns the `mutable_model`
  alert off.
- Melact's scheduler keeps the page's order of the instances a round's writes put off, instead of
  finding it again with `compareDocumentPosition` and a `TreeWalker`: a keystroke over 2,000 rows
  that read their own `offsetTop` takes no DOM steps (6,001 before), and the event table walks 84,356
  nodes (305,503). A component whose only read of the world is a ref it made reads the page
  (`Graph.Reads_the_page`) and keeps its update graph. A `createRoot` client no longer links
  hydration and resume: every Melact bundle is 0.3 to 1.3 kB gzip smaller.
- Less per row and less code, from what the compiler knows: `key=(string_of_int e)` keys a compiled
  row by the int (`Reconcile.int_key`) and `Html.int`/`React.int` texts go to the DOM as numbers
  (`Dom_api.shown_int`), so no number strings are made and V8's 64 kB cache of them never fills;
  definitions lifted for a row function that a loop compiled again are dropped; a delegated handler
  is one lifted definition, as `Events.delegate` now gives the handler's key. Every bundle the size
  ratchet measures is smaller, by up to 0.3 kB gzip. A release law checks with `WeakRef`s that a
  cleared loop keeps nothing it made.
- Dead messages and dead handlers: `meltea-ppx` alerts at a message nothing in the file sends
  (`dead_message`) and at a handler whose every message leaves the model as it is and runs no command
  (`dead_handler`). A message whose branch changes no field no longer queues a draw: ten of the
  ratchet's Meltea programs queue 1 to 3 fewer microtasks.
- Meltea's update graph: `meltea-ppx` reads what each branch of `update` does to each field (kept,
  set to one of a few constants, or set), through helpers, model-valued `let`s and a `match` on
  `(message, …)`. After the mount `Program` calls the view's slice, its page without the statements
  it does not read, with the fields written since the last draw, and every hole of a template there
  is evaluated only when a field it reads was written; a gate no message can close is not emitted.
  On the ratchet's Meltea runs view calls fall from 237 to 94 and hole evaluations from 222 to 104.
- `melact.meltea`, a migration path from hooks to Meltea: `<MelteaProgram program input onReport />`
  runs a Meltea program inside a Melact app (props become messages, messages are reported to
  callbacks, the view is drawn in Melact's flush), and `MelactHtml.element` puts a Melact widget into
  a Meltea view. Both run on the one melhole of the build. `docs/migration.md` is the guide;
  `examples/halfway` and `meltea/examples/migrated` are the same app halfway and at the end.
  `melact-ppx -meltea-hints` names, with an alert, every component whose only hooks are `useState`
  and `useReducer`.
- Melact renders on a server without a DOM: `melact-ppx -server` with `melact.server` (Melange, in
  Node) or `melact.server.native` (native OCaml) writes byte for byte what React 18's
  `renderToString` and `renderToStaticMarkup` write, `useId` and Suspense included, and Melact's
  client hydrates it with the same ids. A 1,000-row page takes 0.26 ms natively and 0.15 ms in Node,
  React 1.1 ms.
- Hydration and resume take the server's nodes over without writing them again: a template whose
  holes are all on elements needs no off-page clone, and `-hydratable` templates leave alone values
  the server's nodes already show. Melact hydrating bench/ssr's 1,000 rows went from 1,001
  attribute writes, 2,005 text writes and 8,012 created nodes to 1, 4 and 12, as React 18 does.
- Pages rendered at build time: `melhole-prerender` puts the HTML a native `-server` build prints
  into `index.html`, with the capture script, and the client resumes it with `Program.resume` or
  `ReactDOM.Client.resumeRoot`. On js-framework-benchmark's runner the benchmark apps paint first in
  70 ms (Meltea) and 72 ms (Melact), vanilla JS in 80 ms; mounted, they took 125 and 164 ms.

## 0.1.0

The first release.

- melhole: views compiled at build time to DOM templates with holes, each hole guarded by `===` on
  the values it reads; keyed loops that re-render only the rows whose item changed; server rendering
  in React's HTML format, natively or in JavaScript, and hydration.
- Melact (`melact`, `melact-ppx`): reason-react 0.17's API without React: components and every hook,
  context, `ReactDOM` and `ReactDOMServer`, `ReasonReactRouter`, `ReasonReactErrorBoundary`,
  `React.Suspense`, React 19's experimental hooks, `ReactDOMTestUtils`, and bindings to npm's
  `react` rewritten to Melact's own functions. An app moves over by changing two lines of `dune`.
- Meltea (`meltea`, `meltea-ppx`): the Elm architecture in mlx, with a compiler that reads `update`
  and `view` to re-render only what a message changed, commands, subscriptions and transitions.

## Before 0.1.0

How the five packages got here, step by step.

- Milestone 1: `melact.view` (templates with holes, hole patcher, keyed reconcile, delegated events), `melact.program` sandbox, hand-written counter example, 26 vitest + jsdom tests.
- Milestone 2: component instances and hooks (`Hook` keys, `Component`, `Context`, microtask flush, effects), `React`, `ReactDOM.Client`; the same test suite passes against reason-react with React 18 and against melact.
- Milestone 3: `melact-ppx` for Reason, OCaml `[@JSX]` and mlx: one template per JSX tree, hook keys per call site, `[@react.component]` and signatures; expect tests in `test/ppx`.
- Runtime trimming: no `Printf`, `Hashtbl` or `Map` in the bundle; keyed lookup by sorted keys. The counter app went from 23.4 kB to 10.2 kB gzip.
- A runtime made of parts: every kind of child carries its own mount and patch code, every hole its own `put_*`, and the component scheduler is installed by the first component. Unused parts drop out of the bundle: the counter app is 5.7 kB gzip with Meltea and 7.5 kB with Melact.
- Compiled walks: the compiler writes out the `firstChild`/`nextSibling` walk to every hole and picks HTML or SVG parsing, so the runtime keeps no paths and no tag table. The counter app is 4.2 kB gzip with Meltea and 5.9 kB with Melact.
- Direct writes: the compiled walk makes typed holes once per clone and the refresh writes them with `set_text`, `set_attr` and friends; no binding table, no indices. The counter app is 4.0 kB gzip with Meltea and 5.7 kB with Melact.
- TodoMVC in Meltea (`examples/todomvc`): routing, editing, `localStorage` saved through jsonkit's `[@@deriving json]`, checked by a model-based law over real DOM events. Meltea gains `Sub.hash`, `Cmd.focus` and `Cmd.port`; subscriptions are typed by their source. Controlled inputs: `value` and `checked` are put back after input when the state did not take it, as in React, for both Meltea and Melact.
- Benchmark and the first half of P0: `bench/` measures the keyed js-framework-benchmark operations against vanilla JS and React 18. The runtime calls its own closures directly (`[@u]`), keeps no `lazy` and no bounds checks, uses `Js.null` positions and a closed type of states; `sandbox` no longer pulls in `Sub` and `Cmd`; handlers are guarded by the values they read; swapped ends of a keyed list are found without sorting, and a list that fills its parent is cleared with one `textContent = ""`. The counter is 3.0 kB gzip with Meltea and 5.6 kB with Melact.
- Compiled keyed loops: `Html.list (List.map row xs)` compiles to `View.each`, which reuses a row whose item is physically the same and whose outer variables (found by expanding local definitions) did not change, without calling `row`. Meltea is 1.09× vanilla JS on the keyed benchmark, Melact 1.10×, React 18 1.42×. `React.element` and `Html.t` are abstract, with `%identity` conversions for generated code.
- Server rendering and hydration: `Served.render` writes HTML with markers around dynamic parts, `Served.hydrate` takes it over (blocks adopt their nodes, lists from the last item back, the compiled walk skips marked ranges) and falls back to a render on a mismatch. `Program.render` / `~start:Program.hydrate` in Meltea, `ReactDOMServer.renderToString` / `ReactDOM.Client.hydrateRoot` in Melact. The browser path only pays a small `View.medium` record: Meltea's counter grows by 65 bytes.
- Less memory per row: a handler hole is one record with its property key computed once per event type, delegated handlers register no cleanup, and the keyed loop no longer keeps row descriptions (it marks rows as kept or fresh while patching); `Reconcile.plan` finds old keys in a small open-addressing table instead of sorting them. 1,000 rows take 1.67 MB of heap in Meltea (was 2.04) and 1.74 MB in Melact (was 2.20).
- Laws for the Vapor-like parts: the keyed loop under random edits (patch equals mount; with the order kept, exactly the rows whose item or projection changed are rendered; an outer change no projection sees writes nothing), pure components (renders and remounts exactly when inputs or identity change), and the reconciler on edit-shaped inputs. Nine mutants of these mechanisms are all caught.
- An optional typed pass in `meltea-ppx` (`staged_pps … -- -typed`): it types the rewritten file with compiler-libs and warns where a view reads a model field that can change in place; the JavaScript of TodoMVC is the same with and without it.
- The same typed pass for `melact-ppx`, shared by both in `melhole.typed`: the untyped rewrite leaves questions (`[@melhole.ask n]`) and sites (`[@melhole.site n]`) with the functions that decide them; after every rewriter the file is typed and the sites decided, and a file that does not type keeps the untyped output exactly. Queries: `Mutability` (`Immediate`, `Immutable_boxed`, `Mutable_inside`, `Unknown`), now also behind Meltea's alert, and `Typed.component` (`Compiled`, `Of_props`). First use: a binding to npm's `Fragment` whose type expands to a component of children becomes Melact's fragment. The dual suite and the reported apps compile to the same JavaScript with and without it; a probe types every variable argument of the dual suite and checks the `Immediate` ones at run time; native laws check both queries on generated declarations; 33 mutants are caught.
- Getting more out of the ppx: the field analysis reads `update` through helper `let`s and through a wrapper, and finds the masks of another module (`open!` over a fallback, with `analysed == M.update` checked once), so TodoMVC is tracked; the Rules of Hooks are checked by the type checker through a `hook` alert on every React hook, re-enabled by `melact-ppx` in branches, loops and callbacks.
- Keyed loops patch in place when the keys keep their order (no plan, a position only for rows that changed), and `Reconcile.plan` returns at once when one side is empty: clearing 1,000 rows went from 1.34× to 1.16× vanilla JS.
- Meltea's compiler reads `update` and `view` for the model fields each message changes and the view reads; a message that changes nothing the view reads does not call the view.
- Components without hooks compile to `View.pure`, with no instance: creating 1,000 rows in Melact went from 1.45× to 1.04× vanilla JS. Keyed benchmark: Meltea 1.16×, Melact 1.17×, React 18 1.64×.
- melhole knows no components: instances, hook slots, context and the scheduler moved to Melact's `melact.runtime`, built on melhole's open child protocol. Melact's `React.array (Array.map …)` compiles to the same keyed loop and selector as Meltea's lists.
- Compiled selectors, after Vue Vapor: the compiler splits a row into the pieces that read outer variables and re-renders only the rows whose pieces changed; selecting a row re-renders two rows.
- `React.Event`, as reason-react 0.14+ declares it, replaces the old `ReactEvent`: every family, read straight from the native event. Delegated handlers see the element they were set on as `currentTarget`, as in React. One law sends random mouse and keyboard events that handlers prevent or stop, and React 18 and Melact must read the same values.
- `React.createElement Foo.make (Foo.makeProps ~label ())`: melact-ppx writes `makeProps` next to every `[@react.component]` (and its `val`), as a call to `make` with a key. `ReasonReactRouter` with reason-react's API. Laws for both run against React 18 and Melact.
- reason-seoul's TodoMVC (reason-react with hooks, `useReducer`, a hand-written context provider, `ReasonReactRouter`) runs on Melact with only its `dune` file changed: `compat/run.sh` walks it randomly five times, 605 steps of clicks, typing, submits and route changes, and React 18 and Melact show the same DOM after every step. Controlled `value` keeps the `value` attribute in step, as React does.
- Transitions, as Vue's `<Transition>` and `<TransitionGroup>`: `Html.transition ~name` and `Html.transition_group ~name` in Meltea, over `Melhole.Transition`. Enter and leave classes, the leaving element kept in place until its transition ends, moves slid with FLIP in a group, the time from `~duration` or the computed style. A hosted child, so apps that do not animate carry none of it (the counter stays 3873 bytes). Seven laws in jsdom with fake timers, and fifteen mutants, all caught.
- Compiled rows: a keyed row that is one lowercase element with a `key` compiles to `View.rows`, whose rows are one record each (`Mounted_row`: root, scope, holes and a `Type.Id` witness) with the refresh called directly; no child description, `with_key` or mounted-child closures per row. Benchmark (Meltea, 1,000 rows): heap 1.68 → 1.40 MB, allocations while creating −34%; replace, partial update, select, clear and append are faster; creating from an empty list now meets a garbage collection inside its window, and its style and layout slow down with the marking, which is what the next steps on memory target. `bench/run.mjs --alloc` samples allocations per function.
- Flat holes: compiled text, attribute and handler holes are the bare node, element and event key; the last written value lives in a slot of the scope's `deps` (`put_text`, `put_attr`, `put_handler`, `listen`). A benchmark row loses its five hole records: 1,000 rows take 1.31 MB in Meltea (1.68 before compiled rows). Two new laws: a hole is written exactly when its value changes and an attribute that becomes `None` goes; an element's own listener for a non-bubbling event goes with it.
- Linked handlers in Meltea, after Inferno's `linkEvent`: an event prop compiles to one handler per site, hoisted to module level (`View.link`), and the element carries only the locals the message reads (`View.put_linked`); the handler reads them from `currentTarget` and builds the message at the click. A benchmark row no longer allocates two closures. Creating 1,000 rows allocates 481 kB (939 before compiled rows), 1,000 rows take 1.23 MB, replace went from ×1.30 to ×1.14 vanilla and the geometric mean from 1.17 to 1.14. A law clicks inside buttons of a list that changes under it and through `Html.map`, and checks every message.
- No closures per item in the loop patch, and no `Curry` in the runtime's hot loops: `compare_inputs`, the browser's `built`, the projections at mount and the in-place path are hand-written loops instead of `Array.for_all2`, `Array.init`, `Array.map` and `Array.mapi`, whose callbacks Melange calls through `Curry`. In profiles of select and partial update `Curry._2` had been the largest single cost.
- Fixed: a keyed loop's fallback and a content hole's plain compilation were built eagerly (`Option.value ~default:`), so every list row was compiled twice and the unused templates and handler sites shipped in the bundle; a hoisted handler site that nothing used could also leave a weak type. Found by a new law: a compiled list holds exactly one listener of its own per row, and none once it stops.
- `Melhole.Witness` replaces `Type.Id` for templates: the stdlib module brought `Obj.extension_constructor` into every Meltea bundle. The counter is 3,865 bytes again. Clearing a list skips rows with nothing to release.
- A dynamic text that is the only child of its element is written through the element (ivi's trick): `textContent` when the element has no text node yet, then `firstChild.data`. No `createTextNode`, no `insertBefore`, no anchor in the walk, and no markers in server HTML: the element bounds the text. Creating 1,000 benchmark rows allocates 438 kB. The Markup laws model the new hole as a slot inserted as the element's only child.
- A compiled list patched by a plan walks its rows back to front itself and makes a position only for a row it creates; a row that stays costs no allocation (swapping two of 1,000 rows used to make 1,000 positions).
- Delegated mouse events skip the handlers of a disabled `button`, `input`, `select` or `textarea` and go on bubbling, as React does: a click on text inside a disabled button no longer runs the button's handler, in Melact and in Meltea. A dual law clicks and presses inside a button that is disabled or not, under React 18 and Melact.
- Transitions: without a `~duration` a phase ends when the element's running animations finish (`getAnimations()`, every `finished`), which counts iterations and animations the computed style does not show; the computed style is the fallback where the Web Animations API is missing. An element that leaves gets `inert`, so it can no longer be clicked or focused. Laws: a row leaves exactly when the last of its stubbed animations finishes, at once with none, and is inert while it leaves.
- Server HTML in React's format, and hydration in document order. `Served.render` writes what React's `renderToString` writes: no markers, `<!-- -->` only between two texts. Hydration runs code the compiler generates per template under the new `-hydratable` flag (as Svelte's `hydratable`), after the template's own refresh has computed the values on an off-page clone; hand-written templates hydrate through their hole paths. React's own HTML, and so server-reason-react's, hydrates in Melact: a dual law renders random pages with npm React's `renderToString`, hydrates them and patches them through a series of changes. Adjacent static texts are now separate nodes, as in React. The walk no longer looks for markers, so the counter is 3,848 bytes; mismatches say what was expected and found.
- Events before the code arrives: `Melhole_server.capture` is a script for the page's `<head>` that records clicks, typing, key presses and submits on the server's HTML, with each target's `value` and `checked` at that moment; the first hydration delivers the events inside its root, in order, through the live event paths, with each target showing its value of the time. A TodoMVC law acts on the server's page before hydration and compares it with a mounted page that got the same actions.
- Fixed: after hydration, a dynamic part followed by a neighbour remembered the neighbour's first node as its end instead of the anchor put back between them, so replacing the neighbour and then the part failed. Found by the dual law on React's HTML; the hydration law now also patches with edits of the first tree, which keeps its structure, and finds it at once.
- A server renderer without a DOM: under `meltea-ppx -server` a view compiles to code that writes its HTML through `melhole.server`, plain OCaml that builds natively and under Melange, in the format of React's `renderToString`. `meltea.server` has Meltea's `Html`, `Cmd`, `Sub` and `Program`, so one module builds for the browser and for the server. `examples/served` is a native server and a client that hydrates its page. Laws: the server's HTML parses into the nodes the DOM renderer writes, hydrates with the server's own elements and patches like a mounted page; a native corpus matches the Melange build byte for byte; floats are written as JavaScript writes them.
- Fixed: a static element inside a dynamic part of a Meltea view (`match ... with true -> <b>on</b> | ...`) built its template again on every evaluation, so it was replaced on every patch instead of kept; its template is now hoisted once.
- Fixed: hydration refused a `<textarea>` with a value, whose server HTML holds the value as text.
- A checkbox gets the `checked` attribute it had at mount, as React's does (`defaultChecked` on the first write). A dual law toggles and remounts checkboxes under React 18 and Melact and compares the property and the attribute.
- Fixed: a child with a `key` outside a list kept its state when the key changed; it is now mounted again, as in React, which is how React code resets a component.
- The model in the page: `Melhole_server.data ~id json` writes JSON into a `<script type="application/json">` with every `<` escaped, and `Served.data ~id` reads it back, so a hydrating program starts from the server's model without running `init` again. A law sends text full of `</script>` and `<!--` through a full HTML parse.
- Fanout alerts in Meltea: `meltea-ppx` follows each frequent event (`onInput`, keys, pointer moves, scroll, drag) through the message it sends and the fields that message's branch of `update` writes to the lists of `view` that read them, through record patterns, `model.field` and `let`s; where they meet, an alert named `fanout` at the handler says that every such event checks all of the list's rows. Literal key branches (`"Enter" -> Add`) are single actions and do not count. The alert compiles to nothing. A native law checks the alerts against an independent model on random modules, with mutants for each step of the path.
- Fixed: TodoMVC's `init` decoded the saved todos twice.
- Pacing in Meltea: messages from pointer moves, scroll, wheel and drag are drawn once per animation frame, as in the Elm runtime; clicks and keys still draw at the next microtask and move a pending frame draw forward. A model-based law over microtask and frame boundaries counts view calls and checks the page.
- `useId` stays a client counter: Melact's hydration writes every attribute from the client render, so ids in `id`, `htmlFor` and `aria-*` agree on the page whatever format the server used.
- Remembered values in Meltea views: a `let` at the top of `view` that calls functions on model fields (`let shown = List.filter … model.items`) compiles to `View.remember`, keyed by the fields and locals it reads, so it returns the same object while they are the same and the holes that read it are skipped. A law counts its computations against the draws where its fields changed.
- Keyed moves use `moveBefore` where the browser has it, so focus, media, iframes and animations inside a moved row survive; `insertBefore` otherwise. A law over random edits of both compiled loops checks that no row is inserted again while `moveBefore` exists.
- Hot reload in Meltea: `~start:Program.hot` takes the model of the program running on the root when the shape of the module's types (a digest `meltea-ppx` writes next to `update`) is the same, and starts from `init` otherwise; with Vite's HMR, TodoMVC shows an edit as the new view of the old state, checked in Chrome. A stopped program drops the messages that still reach it. A law covers both shapes and the old program's silence.
- `Cmd.view_transition`: an update asks for its draw to run inside `document.startViewTransition`, so the browser animates the page; a plain draw where the API is missing. A law with a stubbed API counts the transitions.
- Subscriptions read by field: `meltea-ppx` reads `subscriptions` as it reads `view`, and a program asks for them again only after a draw that changed a field they read; TodoMVC's are asked once. A law counts the calls.
- `View.rows` takes the template, the slot count, one refresh that takes the item and the key function once per loop, so no row builds a description of itself; V8 had already been removing those short-lived records, so allocations stay at about 430 kB for 1,000 rows. Quiet benchmark: Meltea ×1.15, Melact ×1.17, React 18 ×1.70 against vanilla JS.
- Figures redrawn as one system: every figure opens with a kicker, a headline that states its point and one line of context; a new benchmark figure shows time (the work and the overhead apart), bundle size, memory and the swap against vanilla JS and React 18; stale captions fixed (markers, `Served.capture`, row parts).
- A new Melact logo: frames that turn into a funnel around one live hole, in both themes; the frames sway and the hole glows.
- Bindings to npm's `react` and `react-dom` (`external useReducer : … = "useReducer" [@@mel.module "react"]`, also inside a module and used qualified): melact-ppx drops them and rewrites every use to Melact's function, with hook keys as for `React.useReducer`; `useEffect`, `useMemo`, `useCallback` and friends with a dependency array become their `…1` forms. Bindings to anything else stay as they are. reason-react's demo now runs whole, the component that binds npm's `useReducer` included: 37 steps, identical DOM. A dual law runs such a component under React 18 and Melact.
- DOM elements built at run time: `ReactDOM.domProps` (every DOM prop as an optional label with reason-react's types, generated from `Dom_props`), `ReactDOM.createElement tag ~props children`, `createDOMElementVariadic`, `jsx`/`jsxs`, `stringToComponent` and `React.createElementVariadic`. A patch with the same tag keeps the element and writes only the changed props. A dual law checks the page and the element identity against a model under React 18 and Melact; apps that do not use them do not carry the prop table.
- An element that has had a style keeps `style=""` when the style goes, as in React (found by the new dual law).
- `ReasonReactErrorBoundary`: errors thrown while rendering, in a state update or in an effect show the nearest boundary's fallback. The recovery follows React 18 pass by pass, because reason-react's boundary only has `componentDidCatch`: errors caught while rendering keep the one thrown last in the tree and the boundary's children go at commit; an error from an effect drops the children on the next pass, so a fallback that throws there wins over it; passive effects are flushed before a fallback renders; a fallback that throws goes to the boundary above. A dual law sows random fields of boundaries and bombs (render, layout and passive effects, own clicks, parent ticks, rows that mount later, fallbacks that throw directly or from a component) and checks React 18 and Melact against one model at every step; nine of eleven mutants are caught, the other two are unreachable branches. The boundary code is installed by the first boundary, so apps without one carry only the `try` around renders and effects: the benchmark bundle grows from 9.9 to 10.1 kB gzip and the timings do not move.
- Bindings to npm's `react`, two fixes from a report: dependencies typed as an n-tuple (reason-react's own `useEffect3 : (…, ('a, 'b, 'c)) => unit`) pick `React.useEffect3`, an array picks `useEffect1`, `unit` picks `useEffect0`, for every hook with dependencies; and a binding no longer disappears: it becomes a definition that calls Melact's hook with a key of its own (`Hook.unchecked`, so a polymorphic binding stays polymorphic), so a `Hooks` module of bindings works from other files, `useEffect8` with an array of eight included. Uses in the same file still become direct calls with a key per call site. The npm law now uses a tuple binding and a bindings module in another file (polymorphic `useState`, `useEffect8`), and an expect test pins the rewrite.
- Dependency tuples longer than seven (`useEffect8 : (…, ('a, …, 'h)) => unit`) pick `…1` and pass the tuple as the JavaScript array it already is (`Hook.listed`); uses in the same file call the binding's definition. The npm law adds a `useMemo8` over a tuple of eight from the bindings module. The error-boundary law found a rare case: two fallbacks throwing into one boundary in the same pass kept the one processed last instead of the one later in the tree, because a boundary with its children dropped has no nodes to compare; a boundary is now placed by its start anchor.
- `React.component('props)` and `componentLike`, as in reason-react: a `[@react.component]` is `make : props -> React.element` with an abstract, unboxed `props` that `makeProps` builds (the element itself, with its key), and `make` is `%identity`, so JSX stays one call with no props object. Code typed against `React.component` now compiles and runs: wrappers (`let bordered (inner : 'props React.component) = …`), `React.memo`, `React.component`, and modules written by hand in reason-react's style (`[@mel.obj] external makeProps`, `props##text`). `Fragment`, `StrictMode`, `Suspense`, `Context.provider` and `ReasonReactErrorBoundary` take props objects as in reason-react; `React.jsx`, `jsxs`, `jsxKeyed`, `jsxsKeyed` and `ReactDOM.jsxKeyed`/`jsxsKeyed` are added; `ReactDOM.domProps` is the props object and `stringToComponent` gives a `domProps React.component`. A dual law drives a wrapper, a hand-written module, a memo and `React.component` under React 18 and Melact, and keyed rows built with `React.jsxKeyed` must match JSX. The benchmark and the bundle do not change. One break: a `make` written by hand with labels and no `[@react.component]` is no longer a component in JSX (it never was in reason-react); mark it `[@react.component]`.
- Hooks that reason-react 0.17 declares and React 18 has: `useInsertionEffect4` to `7`, `useSyncExternalStoreWithServer` (the client reads its own snapshot and hydration patches what differs), `useDeferredValue` with `~initialValue` (Melact renders without interruption, so it is the value) and `useTransitionAsync`; npm bindings to `useDeferredValue` and to a three-argument `useSyncExternalStore` are rewritten too. A dual law checks them under React 18 and Melact; two mutants are caught. reason-react's `useTransitionAsync` cannot start a transition under React 18 itself: React's start function has `length` 2, so Melange's `Curry._1` applies it partially.
- `ReactDOMTestUtils`, as reason-react 0.17 has it: `act`, `actAsync`, `Simulate` (each sends the native event Melact's handler for the prop listens to: `change` is `input`, `focus` is `focusin`, `blur` is `focusout`; `...WithEvent` lends the event its fields, and its `target.value` or `target.checked` is written to the element), `DOM.value` and the `findBy…` helpers, `prepareContainer`, `cleanupContainer`, `getContainer`, `isElement`, `isDOMComponent` and `isCompositeComponent` (always false: no class components). `isElementOfType` raises, since an element keeps no component type. A dual law drives a page through them in random order under React 18 and Melact; two mutants are caught.
- Bindings to npm React's element functions, from a user report: `createElement` from `"react"` (children as arguments or a `[@mel.variadic]` array), `jsx`, `jsxs` and `jsxDEV` from `"react/jsx-runtime"` (with or without a key) and `Fragment` no longer reach npm's React when they return `React.element`: they become `Melact_npm.created`, where a string tag builds a DOM element from the plain props object and a component is called with its props and children, as React does. A binding that returns a type of its own is left alone, as a deliberate use of npm React. A dual law renders a page through every shape under React 18 and Melact; an expect test pins the report's binding. `React.act` also puts controlled inputs back at once, as React does, instead of two microtasks later (found by the `ReactDOMTestUtils` law).
- Eight findings from a user, each now a test (`test/regress`, built as the report builds: Reason, `(pps melange.ppx melact-ppx …)`):
  hooks are found under `open React` and `React.( … )`, through a module of the file that includes React, and through `-hook-modules` for one in another file;
  a custom hook polymorphic in its value compiles, because a call site's key is hoisted as `unit Hook.key` and used through `Hook.unchecked` (the order of hooks is still checked);
  a `[@react.component] external` to a JavaScript React library's component is a clear compile error instead of a confusing one;
  `dangerouslySetInnerHTML` compiles whatever order the ppx run in, because the compiler reads `__html` through `Melhole.View.html_of` instead of writing `##`;
  the generated props type is `make_props`, so a file's own `type props` no longer clashes;
  `ReactDOM.Ref.t`, `currentDomRef` and `callbackDomRef` exist;
  melact-ppx's npm rewrite is an instrumentation run before the other rewriters, not a whole-file preprocessor, so it sits next to another ppx that has one (server-reason-react.ppx);
  and a binding to npm's `Fragment` with a type of its own is left alone again.
- `ReactDOM.Experimental`'s resource hints as React 19 does them on the client: `preconnect`, `prefetchDNS`, `preload` (nothing without `as`), `preloadModule`, `preinit` (a script, or a stylesheet placed after the last one of its precedence) and `preinitModule` add their tag to the head once per resource. A law checks random sequences against a model of React 19's head; a mutant that ignores precedence groups is caught. Every `as` value carries `[@mel.as]`: when only `object` did, as in reason-react's declaration, Melange turned every other value into `undefined`.
- A file that starts with `include React;`, the usual shape of a module of hooks in reason-react code, has its hooks found as under `open React`, in components and in custom hooks alike (from the same user; a regression test builds such a file).
- React 19's `React.Experimental`: `useTransitionAsync` (pending while its async action runs), `useOptimistic` (an action's updates on top of the state) and `useContext`; async actions are entangled as React 19 entangles them, so every action stays pending and every optimistic update stays until all running actions have settled (found with a probe of React 19). `useActionState` is minimal: reason-react 0.17's binding types its action as returning nothing and gives a `formAction` no form accepts. `usePromise` and `promise` wait for Suspense. A new dual suite runs on React 19 (`test/dual19`, its own React in `test/dual19/env`, mapped by `vite.config.js`), and the rest stays on React 18; its law clicks and releases concurrent actions against a model, and a mutant without entanglement is caught. npm bindings to `useOptimistic`, `useActionState` and `use` of a context are rewritten too.
- `React.Suspense`, with React 19's `use` of a promise (`React.Experimental.usePromise`) and `React.Experimental.promise`: a component reading a pending promise suspends; the nearest boundary shows its fallback; content that has never been shown is dropped and built again, and content already shown stays in the DOM, hidden (`display: none !important`, emptied text) with its state, as React hides it; an update to a waiting boundary renders its children again, and the boundary waits on the newest promise. The boundary is installed by its first use, next to error boundaries, so apps without one do not carry it (the benchmark bundle grows by 0.2 kB raw, the timings do not move). A dual law on React 19 resolves, replaces and pre-resolves promises and clicks a counter inside the boundary; five mutants are caught.
- Two fixes found on the way, for error boundaries too. An exception thrown inside JSX (the compiler evaluates hole expressions while the template is built or updated) is now caught like one thrown before it: the `try` covers a component's build and update as well as its render. And a render that throws halfway through its holes makes its template forget the values it last read (`View.forget`), so the next render evaluates every hole again instead of skipping the one whose guard had already recorded the new value. The error-boundary law gains bombs that throw from inside their JSX.
- From the same user, each with a test in `test/shadowed` (a build with `-open Shadow`, whose `Option`, `Array`, `List`, `String`, `Printf`, `Fun`, `Int` and `Float` are empty): a typed optional prop with a default (`?(tone : Tone.t = A)`, Reason's `~tone: Tone.t=A`) compiles, because the alias melact-ppx adds goes inside the type constraint, so the default is typed by it; the code both ppx generate names `Stdlib.Option`, `Stdlib.Array` and `Stdlib.List`, so a project's own modules under those names no longer break it, and `Stdlib.Array.map` and `Stdlib.List.map` compile to keyed loops as `Array.map` and `List.map` do; `onLoad` is in the DOM prop table (`<img onLoad>`, a `React.Event.Image`), the one prop of reason-react's `domProps` that was missing.
- A build that contains reason-react next to Melact (a library in the emit's closure that requires reason-react) used to compile against one `React` and could import the other, leaving hooks `undefined` with only a bundler warning. Every file melact-ppx compiles now calls `React.reason_react_is_also_in_this_build_remove_it ()`, which only Melact's `React` has: such a build fails to compile with that name, or, if only the JavaScript import went to reason-react's file, fails as the module loads with the same name. The README says how to fix it.
- Three more from the same user. Custom CSS properties (`--gap` through `ReactDOM.Style.unsafeAddProp`) are written with `setProperty` and removed with `removeProperty`, as React does, instead of a `style[name]` assignment that ignores them; the server writes their names as they are, without turning capitals into dashes. `children == React.null` (structural equality) works: `React.null` carries a `TAG` of its own, so Melange's `equal` and `compare` tell it from any other element before they reach the functions an element holds. A dual law sets, changes and removes a custom property beside an ordinary one under React 18 and Melact, and another compares children with `React.null` both ways round; a mutant of each is caught. Reading `props` back from an element cannot be supported without giving every element a props object; the README now says so and what to do instead.
- From a user's real app: a controlled `<input>` lost what was typed on a real keyboard, in Melact and Meltea alike. The value was put back by a listener on the element itself, two microtasks later; a trusted event runs a microtask checkpoint after every listener, so the restore ran before the delegated handler read `event.target.value`. jsdom's `dispatchEvent` runs no microtasks between listeners, so no test saw it. Now, as in React, the delegated listener puts controlled values back after it has delivered the event (`change` is delegated too), and a controlled element registers that delegation even without a handler. `test/browser/typing.mjs` types into accepting, transforming and truncating controlled inputs of both libraries with real key events in headless Chrome; it fails on the old code with every field empty, passes now, and runs in CI.
