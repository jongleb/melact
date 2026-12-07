# The Melact compiler

Melact only looks like React. The surface is reason-react's: components are functions, hooks
keep state, a state change calls the component again. Underneath, the view is compiled the way
[dartea](https://github.com/jongleb/dartea) compiles Elm views: templates with holes, and per
template a generated `refresh` that guards every hole by the values it is computed from.

It relies on the contract React already sets, the Rules of React: rendering is a pure function
of props, state and context. React Compiler relies on the same contract; dartea gets it for free
from Elm.

## Status

Guards are implemented in the shared compiler (`melhole/compiler/free.ml`, `scope.ml`, `element.ml`)
and used by both front ends. The compiler writes out the walk to every hole, and the refresh
writes the holes directly. The runtime is split so that a bundle carries only what the compiled
code calls.

## Guards at the JSX site

The expressions inside a JSX tree only read variables in scope at the JSX site: props, state,
`let`s of the component body, parameters of an enclosing `fun`. For each hole the ppx computes
its free variables, scope-aware, from the AST. Module-qualified names (`String.length`, `Row.make`)
are constants. The ppx then emits, per template site, a refresh function:

```ocaml
View.compiled template (fun frame ->
  let count_changed = View.check frame.slot_0 count in     (* one === against the last count *)
  frame.slot_0 <- Input count;
  let rows_changed = View.check frame.slot_1 rows in
  frame.slot_1 <- Input rows;
  View.put_handler frame.click key dec;                    (* handlers: swapped, never guarded *)
  (match count_changed with
   | Unchanged -> ()
   | Changed -> View.write_sole_text frame.label (string_of_int count));  (* evaluated only now *)
  match rows_changed with
  | Unchanged -> ()
  | Changed -> View.set_content frame.rows_hole (React.array (Array.map row rows)))
```

`View.check slot value` compares `value` with the dependency the frame remembers, and the refresh
stores the new one. On mount nothing is remembered yet, so every hole is evaluated once. A hole whose free
variables are all physically unchanged is neither evaluated nor compared, and a nested JSX tree
inside it is not built at all: `lazy` everywhere, without writing it.

A hole that reads several variables writes when any of their changes is `Changed`
(`if c0 == Changed || c1 == Changed then …`): no match, so warning 4 (fragile match) has nothing to
flag, and the compiler's exhaustiveness check, exponential in the alternatives of an or-pattern, never
runs on it.

A local function is a fresh closure on every render, so a guard on it would always fire. A hole that
calls one, such as `(button "run" "Create 1,000 rows" Run)` with `button` defined in the view, is
guarded instead by what the function captures, looking through further local definitions. A
helper that captures nothing outer is evaluated on mount only.

### What is never guarded

- event handlers: a fresh closure each render, swapped on the element without touching the DOM;
- an expression that reads mutable state: `!r`, `r.contents`, `r.current`, `Js.Date`,
  `Js.Math.random`, an assignment, or a variable bound by `for`/`while`;
- an expression with no free variables is constant: evaluated on mount only.

## A runtime made of parts

Nothing at run time interprets a description of the whole view. Every kind of child (text, list,
keyed list, template block, memo, portal) is a value that carries its own code to mount itself and
to patch a mounted child of its kind, and every hole is a typed value written by its own `set_*`.
A bundle therefore contains only the parts its compiled code names.

melhole knows no components: like Elm, it has views that are functions and children that are
values. The child protocol is open (`View.host`, `View.live`, `View.hosted`), and Melact implements
React's components on it in its own library, `melact.runtime`: instances with hook slots, effects in
commit order, context and the scheduler. Meltea never links any of it.

## Compiled walks

The compiler knows the shape of every template, so it writes out how to reach each hole on a
fresh clone, sharing every step:

```ocaml
View.template (Template.html "<p>a<!---->b<!----><b></b></p>") (fun p ->
  let n0 = Template.first p in
  let n1 = Template.next n0 in
  ...
  { text_1 = View.text_at { parent = p; before = Template.next_or_end n0 }; ...; slot_0 = View.unset })
```

It also decides at compile time whether the root is an SVG element. The runtime keeps no paths
and no tag tables. A law checks the walk: interpreted over the parsed HTML, every step starts
from a node reached before it and lands on the node the hole names.

## Direct writes

The walk makes the holes once per clone: a text node, an element, a property, a place for child
content. They go into one record, the clone's frame: for every template the compiler declares a
record type with a field per hole (its type a parameter, so the compiler need not name DOM types)
and a mutable field per value the refresh remembers. The frame is all a mounted clone keeps; there
is no scope, no array of dependencies and no tuple of holes beside it. The refresh takes the frame
and writes each hole directly, `write_sole_text frame.label (string_of_int count)`, with no index,
no table of bindings and no "not bound yet" case. Mounting is the same refresh on a fresh frame,
whose fields hold `View.unset`, so every check reports a change and each hole expression appears
once in the generated code. A later render of the same JSX site finds the mounted frame through its
template's witness and gives it to the refresh typed, without `Obj`.

What a frame needs at moments only the runtime sees is generated per template too, and shared by
every clone: what to do once the root is placed (refs get their element), when it goes (content
released, direct listeners removed, refs called with null), and, in Melact, after a render threw
halfway (every remembered value forgotten). A mounted child of any kind is itself one value: what
it is (text, list, compiled template, a library's component) and what it holds; visiting its
nodes, finding its first one and releasing it are functions of that value, and a library's own
kind of child (Melact's components, transitions) gives them once per kind, not as closures per
child.

## Compiled lists

`Html.list (List.map row items)` in a content hole compiles to a keyed loop, `View.each`, instead
of a list of row descriptions. `Html.array (Array.map row items)` compiles to the same loop over the
array as it is, so a model that keeps its rows in an array swaps two of them with one copy of the
array instead of converting a list both ways: on the keyed benchmark's swap that took Meltea's
script from 0.67 to 0.41 ms. The compiler finds what a row reads besides its item: the free
variables of `row`, looking through local `let` definitions. If none of them changed and an item is
physically the same as before, the loop keeps the row as it is and never calls `row`.

Melact compiles the forms reason-react code writes lists in: `React.array` over `Array.map`,
`Belt.Array.map` or `Js.Array.map ~f`, called directly or through `|.` and `|>`, and `React.list`
over `List.map`. `Array.mapi`, `Belt.Array.mapWithIndex` and `Js.Array.mapi ~f` give a numbered
loop: a row that reads its index is drawn again when its index changes, and a row whose index is
ignored compiles as a plain one. A law runs every form against React after random edits.

A bare `Array` or `List` may be other than Stdlib's: opened, a module of the project, or brought by
a `-open` flag, none of which a file shows, and Belt's takes the collection first. So the row of an
unqualified `map` is the argument written as a function, inline or by a `let`, and a `mapi`, or a
`map` neither of whose arguments is seen to be a function, stays as written.

With `-typed`, the type of the call decides what the syntax cannot. When both arguments of an
unqualified `Array.map`, `Array.mapi` or `List.map` are names or fields, as in
`Array.map(renderRow, items)` with `renderRow` from props, both loops are built and the type of `map`
at the call picks the one whose function faces the collection: Stdlib's
`('a -> element) -> 'a array -> element array` takes the row first, a project's
`'a array -> ('a -> element) -> element array` takes it second, and the row of a `mapi` must take an
`int` before the item. When the items are `int` too, index and item cannot be told apart and the
call stays as written. The loop not taken leaves nothing behind: the alternatives travel in an
attribute, so that what they lift to the top of the module survives until the site is decided, and
then every lifted definition that only a discarded alternative used goes. A law in
`test/typed/melact` runs each such form against its twin written with the full path
(`Stdlib.Array.map`, `Belt.Array.map`, `Stdlib.List.map`, `Stdlib.Array.mapi`), which the untyped rule
already compiles to a loop, and checks the same DOM and the same calls of the row after every step;
four mutants (no decision, the order swapped, `int` items taken as decided, the leftovers kept) each
break the law or the build. No file of the corpus has such a call, so its output is unchanged.

When an outer variable does change, the loop does not re-render every row. As in Vue Vapor's
selectors, the compiler splits the row into its item and the smallest pieces without JSX that read
outer variables (its leaves), for example

```ocaml
match selected with Some id when id = item.id -> "danger" | _ -> ""
```

and emits a projection that evaluates only those leaves for an item. A row is re-rendered only when
its projection changed: selecting a row of 1,000 re-renders two. Leaves that build fresh values
(closures, records) never compare equal, so such rows simply re-render; that is slower, never wrong.
A law runs random messages against a view whose rows read two outer values and compares the page
with a fresh mount.

The loop remembers the list it was drawn from. When the next render passes the same list (`===`)
and no outer value changed, the loop does nothing at all: no array is made from the list and no row
is looked at. When only an outer value changed, the rows are reselected over the array already made.

Re-projecting is still a pass over every row, so the compiler also recognises the leaves that pick
rows by key, `match o with p when x = i -> a | q -> b` (or `if e = i then a else b`) where `p` binds
`x` alone, `q` binds nothing, `o` reads no row name and `i`, `a`, `b` read no outer one. Such a
leaf is a selector: the loop gets the key `o` chooses this render (`match o with p -> Some x | _ ->
None`), a function from a row to its key `i`, and, once per site, the bits of the outer inputs the
row's other pieces read. When only inputs that no other piece reads change and every item is the
one it was, the loop looks up the rows whose key the selector chose before or chooses now in a
JavaScript `Map` from key to rows (built at the first such change, dropped when items change or
move) and re-projects those alone; otherwise it takes the pass above. `=` is structural, so the
`Map` is used for it only when the keys are numbers, strings or booleans, and for `==` always.
Selecting a row of 1,000 now projects two rows instead of 1,000. Laws over `View.each` (numbered
or not) and `View.rows` with string, tuple, shared-object and index keys, duplicated across rows,
compare every patch with a fresh mount and count renders and projections; mutants that keep the
`Map` across edits, forget the old key, ignore another piece's input or drop the primitive check
each break them, and a dual law selects component rows against React 18.

When a row is a single lowercase element with a `key` (after any `let`s), the compiler goes one step
further and emits `View.rows` with what all rows share, once per loop: the template, the root of a
row's frame, one refresh that takes the item, and a function from an item to its key; the
`let`s before the element are repeated in both, after the item. No row allocates a description of
itself. The loop keeps one record per row and calls the refresh directly. A row no longer needs a child description, a `with_key`
wrapper or the three closures of a generic mounted child. Creating 1,000 rows of the benchmark
allocates a third less, and the heap with 1,000 rows shrinks from 1.68 to 1.40 MB. Text, attribute
and handler holes are flat as well: the generated holes are the bare text node, element and event
key, and the last value written to a text or attribute is kept next to the guarded locals. With
both, 1,000 rows take 1.31 MB.

In Meltea an event prop is a message, so its handler does not need to be a closure per element.
The compiler hoists one handler per site to module level (`View.link`): a function of the locals
the message reads and of the dispatch. The element carries only those locals (`View.put_linked`
writes them to a property named after the site); the shared handler reads them from the event's
`currentTarget`, which delegation sets to the element, and builds the message when the user
clicks. With `Html.map` the dispatch changes and the site makes a new shared handler, once per
render rather than per element. A benchmark row now allocates no closure: 1,000 rows take 1.23 MB,
and creating them allocates half of what it did before compiled rows.

A row is now its frame and nothing else: the root element, the holes the refresh writes and the
values it remembers, in one record of the template's own type. The loop keeps the frames in one
array and reaches a row's root through a function generated once per loop site; the template's
witness, checked once per patch rather than per row, proves the frames' type, and a hole that
switches to another loop builds that loop afresh. A text or attribute whose value is a local
itself, `string_of_int` of it or `Some` of it changes exactly when the local does, so it keeps no
value of its own. The benchmark row went from four JavaScript objects and two array stores (the
row record, its scope, the dependency array and the holes tuple) to one object of nine fields: 1,000 rows
take 1.07 MB instead of 1.19. Melact's rows gain more, because every mounted child lost its three
closures and every content hole its cleanup closure and the child description it kept for an
identity check (1.61 to 1.26 MB), and the app benchmark's 2,009 components take 2.82 MB after
mount, where they took 4.93 and React takes 4.00.

A dynamic text that is the only child of its element (`<td>(Html.int id)</td>`) is not a slot at a
position but a hole on the element: the first write sets `textContent`, later writes go to
`firstChild.data`. The template keeps the element empty, the walk stops at the element, and server
HTML needs no markers around such a text, because the element already bounds it. Rows of another
shape, or components such as Melact's `<Row>`, keep `View.each`.

### Nothing per row that the compiler knows

What the compiler knows about a row is not kept per row.

- A key written `string_of_int e` is kept as the int (`Reconcile.int_key`), compared with `===` and
  hashed as a number. Nothing makes a string of it, so the keys array holds small ints and no
  strings.
- A text written `Html.int e` or `React.int e` is given to the DOM as the number
  (`Dom_api.shown_int`), which writes the same text. With int keys, a page that shows a few
  thousand distinct ints makes no strings of them, and V8's cache of the strings it made from
  small ints, which grows to 64 kB and stays for the life of the page, never fills.
- A row function that a loop compiled leaves its first compilation behind: `let row item = <tr ...>`
  is compiled where it is defined and again, as rows, where `List.map row items` uses it. The
  definitions lifted to the top of the module for the unused one (its template, its handler keys,
  its handler sites) are dropped, so the page neither parses a second template nor ships it.
- Lifted definitions are numbered per file, so a file that lifts `__melhole_template_2` and opens
  another file's module locally (`TosT.(<a href=(f "x")>…</a>)`, `let open`) would read that module's
  `__melhole_template_2` inside the open. A lifted value that code inside a local open refers to is
  named after its file as well (`__melhole_template_2_TosUsat`); the others keep their short names,
  which the entry module of a bundle exports as they are.
- A delegated handler is one lifted definition, `Events.delegate "click"`, which listens at the
  document once and gives the property the element keeps its handler under; nothing that only
  registers stays behind when the handler's template goes.

### Long lists in groups

On a long page most of the work is the browser's: style, layout and paint of rows nobody sees.
`content-visibility: auto` lets it skip an element out of view, but set on every row it halves the
creation of 10,000 rows and makes updates slower (496 → 253 ms and 66.5 → 85.3 ms, Chrome 151, 4x
CPU), because each row becomes its own containment. On groups of 100 rows it gives 65.5 ms and
6.4 ms. `View.chunks`, offered as `Html.chunks` in Meltea and `MelactLayout.chunked` in Melact,
cuts a keyed list into groups of `size` rows (default 100), each a wrapper (default `div`) with
`content-visibility: auto; contain-intrinsic-size: auto <size × row height>px`. Groups are elastic,
as in a B-tree: a row stays in its group while the group exists, so a filter only removes rows inside
their groups and moves none; a new row joins the group it lands in while that group has room, and
otherwise opens a group beside it; an insertion that overfills a group moves the rest of that group
into a new one; and only when there are more than twice as many groups as a dense packing would make, two
neighbouring groups that would fit in one, one of them less than half full, are merged. Only rows that change places across groups move, with their node, component instance
and state. On the log viewer this took the scenario's moves from 29,467 to 13,678 and its DOM
mutation records from 83,253 to 51,733, for 64 more group wrappers made. It is a
choice, not the default: the wrappers change the DOM, so selectors such as `:nth-child` and a
`<ul>`'s content model see them, and a filter that removes most rows costs more than without groups.
On the corpus's log viewer (a Melact build with groups against one without, 1x CPU, 5 runs):
mount 300 → 75 ms, toggling line wrap 448 → 23 ms, selecting ranges 382 → 149 ms, clearing the
query 698 → 272 ms, appending 30 batches 702 → 455 ms, and typing a query 95 → 128 ms. A law edits
random keyed lists in groups of random sizes: rows show in order, groups hold at most `size` rows,
and every row that stays keeps its node in whatever group it lands; a Melact law moves stateful rows
within and across groups and they keep their counts. Making moved rows again, or rebuilding the
groups, breaks them. Groups are written on the client only; a server page shows the rows ungrouped.

### One block removed or added

When the outer values are kept and the list only lost or gained one block of rows, the loop finds
the longest run of physically equal items at both ends and touches only the middle: it removes the
rows that went, or mounts the new ones before the first row that follows them. Loops of components
(`View.each`) do the same when rows ignore their index; a row that shows nothing is skipped when
looking for the node to insert before. Removing a row or
appending 1,000 compares each kept item once and builds no plan.

### A few rows that change places

When a compiled loop keeps its length and its outer values, and at most 64 rows changed places
among themselves (a swap, a short shuffle), it does not plan the whole list: it finds the rows
whose key changed, matches each to the row it came from, moves exactly those, last first, and
refreshes only rows whose item changed. Swapping two rows of 1,000 moves two rows, as hand-written
code does. A law with repeated keys checks that no old row is taken twice.

### Moves that keep state

A keyed row that moves is moved with `parentNode.moveBefore` where the browser has it (Chrome 133,
Firefox), so a focused input, a playing video, an iframe or a running CSS animation inside the row
survive the move, as with Preact 11 and Solid; elsewhere, or if `moveBefore` refuses (a node outside
the document), it is `insertBefore` as before. A law stubs `moveBefore` and checks over random
edits of both compiled loops that no row is ever inserted again and that the page is right.

## Server rendering and hydration

`Served.render` renders a view into HTML in any JavaScript environment with a DOM (a server with
linkedom or jsdom, a build step), in the format of React's `renderToString`: no markers around
dynamic parts, a `<!-- -->` comment only between two adjacent texts, and nothing for an empty text.
server-reason-react writes the same format natively, so a Melact app can render on an OCaml
server with it and hydrate in the browser with Melact.

`Served.hydrate` takes such HTML over in document order. Without markers, a dynamic part's extent
is known only once its value is known, so the compiler generates, for every template, an `adopt`
function next to the walk and the refresh: it goes through the template's static structure and
the server's nodes together, checks every static element and text, takes a text hole's node, puts
back the anchors the template keeps between neighbours, and hands each content hole's child a
cursor; the child takes exactly its own nodes (a text one, a template one element, a list as many
rows as it has) and the cursor moves on. A template with text or child holes needs their values
first: `adopt` asks for them, and the template's own refresh runs on an off-page clone whose content
holes only remember their children. A template whose holes are all on elements (attributes, a sole
text, handlers), like a table row, needs no clone. Then the refresh runs once more on the adopted
holes, to set handlers; templates compiled with `-hydratable` write through functions that, while
hydration is taking nodes over, leave alone an attribute, a text, a field's value or a checkbox's
state the server's node already shows. If the HTML does not match, hydration falls back to a plain
render, as React does, and the error says what it expected and what it found. Hand-written
templates (`Template.make`) are taken over by an interpreter that follows their hole paths.

Melact hydrating bench/ssr's page of 1,000 rows rewrote what the server had written: a clone of the
row template per row and, on the page, a class and two texts per row (1,001 attribute writes, 2,005
text writes, 8,012 nodes created, 3,008 mutation records). Now it writes 1 attribute and 4 texts and
creates 12 nodes (the page's outer template, once), with 7 mutation records, as React 18 hydrating
the same HTML does (1, 4, 0 and 7). A law on random pages with every kind of part
([`test/served`](../test/served)) watches the page while it is hydrated: no attribute, no text, no
element and no non-empty text is written, added or taken away. Writing attributes, texts or field
values without looking at the server's node breaks it, and always making the clone breaks the
ratchet's count of created nodes.

`adopt` costs about a fifth of a small app's bundle, so it is generated only with the ppx's
`-hydratable` flag, as Svelte's `hydratable` option: `(pps melact-ppx -hydratable)`. Without it the
server's HTML shows until the app mounts over it. Laws: on random trees of every kind of child,
hydration shows what mounting shows, the only comments left separate two texts, the page holds
exactly the elements the server sent, and patching afterwards matches mounting; TodoMVC hydrates a
random model and then behaves like a mounted one; and a dual law hydrates the output of React's own
`renderToString` for random pages (adjacent texts, static text next to dynamic text, keyed lists,
conditional blocks, components, neighbouring dynamic parts), then patches it through a series of
changes, under React 18 and under Melact.

### Events before the code arrives

Between the server's HTML appearing and the code hydrating it, a page looks alive and is not:
clicks and typing go nowhere. `Melhole_server.capture` is a script of a few hundred bytes for the page's
`<head>`, after Angular's event contract: it listens on `document` in the capture phase for
`click`, `dblclick`, `input`, `change`, `keydown`, `keyup` and `submit`, and keeps each event with
the `value` and `checked` its target had at that moment. The first hydration stops it and, once
the program is running, delivers the events inside its root in order: a delegated type through the
same path as a live event, any other type to the handlers from the target up to the root. Before
each event the target gets back the value it had then, so an `onInput` that reads the field sees
what was typed by that keystroke, not the field's final text; afterwards the final values return,
and a controlled field is put back from the state as after any input. A native server writes the
script; it is a string in `melhole.server`, which builds natively and under Melange. A law types, presses Enter and clicks on
TodoMVC's server page before hydration, and the page must then match a mounted page that got the
same actions, and keep matching through later ones.

`Program.resume` starts a served Meltea program without taking its page over: it runs no view and
touches no node, and listens on `window`, in the capture phase, for the first click, double click,
input, change, key, submit or pointer press inside its root. That input takes the page over at once,
as `Program.hydrate` does at startup, and then goes on to the handlers it just attached, its target's
value and checked state as the user left them; a message from a command or a subscription takes the
page over at its draw, and events the capture script kept take it over at the next microtask and are
replayed, as with `hydrate`. It moves the work rather than removing it. On a served TodoMVC
([`bench/resume`](../bench/resume/run.mjs), headless Chrome, a click pressed for 80 ms) the main
thread's work over the load falls from 84 to 67 ms with 1,000 rows and from 228 to 158 ms with 5,000,
and at 4× CPU throttling from 266 to 200 ms and from 899 to 634 ms, with 134 ms of blocking time
gone; the first click pays the takeover instead (its longest task 5 → 33 ms and 15 → 98 ms at 4×),
mostly hidden because the pointer press starts it, so that the time from the press to the paint after
the click stays 89 ms with 1,000 rows and grows from 106 to 125 ms with 5,000. Taking over in an idle
callback after the first paint saves nothing: it is the same single long task. `hydrate` stays the
default; `resume` is for long pages that are mostly read. Laws, on a page whose model records every
message in order: after random inputs before and after the code arrives, route changes and command
replies, a resumed page shows what an eagerly hydrated page and a mounted page show; with no early
input it runs no view and changes no node until its first input; that input runs the view once,
keeps every element the server sent and creates none. Skipping the replay, taking over twice, losing
the first input, replaying before taking over, taking over at startup, dropping the typed value and
taking over with the current model each break one of them.

### Without a DOM: the server renderer

`Served.render` needs a DOM, so on a server it needs jsdom or linkedom, and it cannot run in native
OCaml. Under the ppx flag `-server` (meltea-ppx, melact-ppx) a view compiles to code that writes its HTML
instead: the static markup of each JSX tree is joined at compile time into as few strings as
possible, and every dynamic part becomes one call into `melhole.server`, a library of plain OCaml
that builds natively and under Melange. For the counter:

```ocaml
Melhole_server.markup w "<div class=\"counter\"><button>-</button><output";
Melhole_server.attribute w "class" (Some (if count < 0 then "negative" else ""));
Melhole_server.markup w ">";
Melhole_server.dynamic_text w (string_of_int count);
Melhole_server.markup w "</output><button>+</button><button";
Melhole_server.attribute w "disabled" (if count = 0 then Some "" else None);
Melhole_server.markup w ">reset</button></div>"
```

The format is React's `renderToString`: `<!-- -->` only between two texts, nothing for an empty
text, `checked=""`, a textarea's value as its text, a style as `name:value` pairs with hyphenated
names, void tags closed with `/>`, and `&<>"'` escaped. Where the node before a static text is
known at compile time (a tag, or another static text), the separator is decided there; after a
dynamic part the writer decides it from the last node it wrote. Floats are written as JavaScript's
`String` writes them, shortest digits that read back to the same float with ties to even, so a
native server and the browser agree. Handlers and refs are dropped, but still typed, so the module
must type-check the same way on both targets.

`meltea.server` has the same `Html`, `Cmd`, `Sub` and `Program` modules as `meltea`, so one module
with the model, `update` and `view` builds twice: against `meltea` for the browser and against
`meltea.server` with `meltea-ppx -server` for the server, natively or in Node. Commands and
subscriptions are inert there. [`meltea/examples/served`](../meltea/examples/served) is a native server that
writes a page with the capture script and the counter, and a client that hydrates it.

The model goes into the page as data, so the browser starts from it without running `init` and
its commands again: `Melhole_server.data ~id json` writes a `<script type="application/json">`
with every `<` written as `\u003c`, and `Served.data ~id` reads the text back. A law puts random
text full of `</script>`, `<!--` and `<script>` through a full HTML parse and reads it back
unchanged, with nothing after the script swallowed.

Laws, on a view with every kind of part (texts next to texts, empty texts, attributes of every
type, a style, a checkbox, a textarea, rows, a keyed list, `Html.map`, `Html.memo`, a
transition, void tags): the server's HTML parses into the same nodes, separators and attributes as
the DOM renderer writes; the browser hydrates it with none of its own elements and then patches
like a mounted page; a native corpus of 300 pages is byte for byte what the Melange build writes;
and floats are written as `String` writes them, for random doubles under Melange and natively.

The writer is fast under both backends. Escaping returns the text itself when it holds none of
`&<>"'`, and copies by slices otherwise. Natively the HTML goes into a `Buffer`; under Melange it is
one JavaScript string grown with `^`, which V8 joins as a rope, because Melange's `Buffer` is built
on `Bytes` and costs a copy per character. A 1,000-row page renders in 0.16 ms under Node (React's
`renderToString`: 1.2 ms; it was 2 ms before) and in 0.26 ms natively; a mutant that skips escaping
breaks two served laws.


### Melact without a DOM

`melact-ppx -server` compiles reason-react components the same way, against `melact.server`
(Melange, in Node) or `melact.server.native` (native OCaml): the same `React`, `ReactDOM` and
`ReactDOMServer`, where `renderToString` and `renderToStaticMarkup` write what React 18's write,
byte for byte. A server build is one more stanza, `(libraries melact.server) (preprocess (pps
melange.ppx melact-ppx -server))`. Natively the API is the portable part of reason-react's, with
records where reason-react has JavaScript objects: a provider's `makeProps` builds
`React.Context.props`, and `dangerouslySetInnerHTML` takes an object with an `__html` method.

An element is a writer. A component writes itself when its parent writes it: it renders once with
fresh hook slots (`useState` and `useReducer` give their initial state, `useMemo`, `useCallback` and
`useRef` their first value, `useContext` the value of the provider being written around it), and
effects of every kind never run. A state set while the component renders makes it render again with
the update, as React's server and Melact's client do, and a dispatch afterwards
is dropped. Handlers and refs are typed and dropped. A Suspense boundary is written as
`<!--$-->…<!--/$-->`; if a child throws, what it wrote is taken back and the boundary is left to the
client, `<!--$!--><template></template>`, the fallback, `<!--/$-->`, as React writes it in
production. An error boundary writes its children, as on React's server.

The format follows React's server rather than the DOM: attributes in reason-react's order (the order
of its `domProps`, with `?label` props after the others), React's names (`tabindex`, `readonly`, …),
`cols`, `rows`, `size` and `span` only from 1, an input's `checked` and `value` last, a textarea's
value as its text and a select's value as `selected=""` on its options (also on options written by
components below it), one more newline at the start of a `textarea`, `pre` or `listing` whose
content starts with one, and style values trimmed. Elements built at run time
(`ReactDOM.createElement`, `createDOMElementVariadic`, `React.createElement` of `stringToComponent`,
`ReactDOM.jsx`, npm-style `createElement` of a tag) go through the same rules from their props
object.

`useId` gives React's ids, `:R` and the position's tree id: every JavaScript array of children
(`React.array`, a JSX list of two or more children, a fragment, the variadic children of
`createElement`) numbers its items, a component that took an id numbers its output as the only
child, and a component's second and later ids add `H` and a count, as React's `pushTreeContext`
does. The compiler knows the arrays of a template, so each content hole carries its path of
positions; the writer keeps the position. Melact's client numbers positions the same way while it
hydrates: the generated `adopt` passes each content hole's path, lists number their rows, and an
instance that takes a server's nodes keeps its position, so `useId` there gives the server's id;
components mounted later keep Melact's own ids. One difference remains: a JSX fragment with one
child and the one variadic child of `createElement` stay lists on the client, so that the child
keeps its state when the same place later shows more children, as under React; a `useId` right below
them is numbered as an array item there, and hydration writes the client's id. Hydration also takes
React's Suspense markers over (and renders a boundary the server left to the client), and keeps the
server's `dangerouslySetInnerHTML`. The client now also writes an `option`'s `value` as an
attribute, so a `select` in the same template finds its option, and a `textarea`'s `defaultValue` as
its text.

Laws, on random pages of components with every hook, nested providers, ids in arrays, fragments and
components, forms, styles, attributes, elements built at run time, Suspense with children that
render or throw, render-phase updates, floats and texts next to texts
([`test/mserver`](../test/mserver)): Melact's server under Melange writes exactly what React 18's
`renderToString` (a boundary left to the client as in production) and `renderToStaticMarkup` write
for the same reason-react code; a native corpus is byte for byte the Melange output; no effect runs
on either server; and Melact's client hydrates the HTML with the server's own elements and ids, also
after a hydration that failed, then patches like a mounted page. Mutants that drop a text separator,
skip escaping, run effects or layout effects, ignore a provider, number array items from 0, forget
the position below a component that took an id, ignore the JSX children's positions, do not reset
the client's position, number every row of a list alike, keep source attribute order, write an
input's value before `checked`, ignore a select's value, drop the leading newline, drop render-phase
updates, drop Suspense markers, keep what a failed Suspense child wrote, make fresh refs in a
render-phase pass, keep untrimmed styles, write `rows` below 1, keep separators in static markup,
rewrite the server's inner HTML or keep React's markers on the client each break a law (24 mutants).

On the SSR benchmark (1,000 rows, median of 200 renders, Node 26), Melact's server renders a page in
0.26 ms natively and 0.15 ms under Node, where React 18's `renderToString` takes 1.1 ms, Svelte 5's
0.04 ms and Meltea 0.27 and 0.15 ms; with 10,000 rows 3.0 and 1.8 ms against React's 17.7 ms.
Before, Melact's `renderToString` needed a DOM in Node and was 13 to 55 times slower than React.

`ReactDOM.Client.resumeRoot` is Melact's own, not React's: it leaves a server's page as the server
wrote it, rendering no component and running no effect, until the first click, key, input, submit or
pointer press inside the container, through `Served.resumable` as Meltea's `Program.resume` does.
That input hydrates the page as `hydrateRoot` does and flushes its effects, layout and passive,
before it reaches its handlers, as React 18 does for a hydration a discrete input forces. A law on
random server pages: before the first click the page's markup is unchanged and no effect has run;
the click keeps every element the server sent, finds as many effects run when its handler runs as a
hydrated page does, and leaves the page as a hydrated page that got the same click. Taking over at
startup, running no effect after the takeover, or only the layout ones, each break it. Melact's
hydration is cheap, so the gain is modest: on a served page of 5,000 rows at 4× CPU throttling the
main thread's work over the load falls from 1,119 to 1,012 ms and its blocking time from 645 to
609 ms, while the first click pays the takeover (to paint 38 → 175 ms); with 1,000 rows at 4×, 243
to 193 ms and 95 to 74 ms. The rest of the load is the browser parsing, styling and laying out the
page. `hydrateRoot` stays the default; `resumeRoot` is for long pages that are mostly read. A root
keeps the takeover as closures that `resumeRoot` makes, so a client that only calls `createRoot`
links none of it (`Served.resumed`, hydration, the replay of early inputs): about 0.9 KB gzip less in
every such bundle.

### Rendered at build time

A page whose first view does not depend on the request can be rendered once, when the app is
built. The server renderer is native, so dune runs it as a build step: the module with the model and
the view builds a third time, natively under `-server`, a one-line executable prints the HTML of the
initial model or element, and `melhole-prerender` puts that HTML into the app's `index.html`. The
browser paints the page as soon as it has parsed the HTML and its styles, and the client resumes
the page instead of mounting it: no view runs and no node changes until the first input takes the
page over.

An app opts in with four pieces ([`bench/meltea/prerendered`](../bench/meltea/prerendered) and
[`bench/melact/prerendered`](../bench/melact/prerendered) are complete examples):

1. The model, `update`, `view` and the initial model in a module that also builds natively, with no
   `Js` and no DOM. Melact code that calls `Js` keeps those calls in a small module with a native
   twin (`bench/melact/host.ml`: a random word and an array filter, `Random` and `List` natively).
2. The client resumes: `Program.sandbox ~start:Program.resume ~init:Page.init …` or
   `ReactDOM.Client.resumeRoot root <Page.App />`, compiled with `-hydratable`.
3. A native executable that prints the first page, against `meltea.server` with `meltea-ppx
   -server` or `melact.server.native` with `melact-ppx -server`:

   ```ocaml
   let () = print_string (Program.render ~view:Page.view Page.init)
   let () = print_string (ReactDOMServer.renderToString <Page.App />)
   ```

4. A rule that writes the page from the app's own `index.html`, here called `shell.html`:

   ```
   (rule
    (target index.html)
    (action
     (with-stdout-to %{target}
      (pipe-stdout
       (run %{exe:render/render.exe})
       (run %{bin:melhole-prerender} --capture main %{dep:shell.html})))))
   ```

`melhole-prerender [--capture] ROOT_ID SHELL.html` reads the HTML on its standard input and finds
the start tag whose `id` is `ROOT_ID` (in double or single quotes, after a space; comments are
skipped and a `>` inside a quoted attribute does not end the tag). The element must be empty: a
newline left inside it would be a text node the view does not have, and the takeover would mount
the page anew. The HTML goes right inside it, and with `--capture`, `Melhole_server.capture` goes in
a script right before `</head>`, so that clicks and typing before the code arrives are replayed when
it takes the page over. A shell with no such element, a filled root, or no head before the root for
the capture script is refused with a message. The tool does not care who wrote the HTML: a Melact
app whose code calls `Js` everywhere can render under Node with `melact.server` instead and pipe
the output the same way.

What the build renders is what the first input takes over, so it must be the page the client starts
from. Values the view does not read may differ: the benchmark's Meltea model holds a random seed for
its labels, drawn in the browser, and the build renders it with seed 0.

Where the script goes decides whether the build-time page is seen sooner. A deferred script that
arrives quickly runs before the first frame, and a large one competes with the stylesheets for the
connection, so with `defer` the benchmark pages painted no sooner than the mounted ones. The shells
of `bench/*/prerendered` load the bundle from a one-line script at the end of the body that adds the
`<script src>` after the first frame (`requestAnimationFrame`, then `setTimeout`), and the capture
script keeps any input made meanwhile. On js-framework-benchmark's own runner (its `40_sizes` and
`21_ready-memory`; 15 rounds, one framework per run, the five in a shuffled order each round, on a
machine at a load of 10 to 18, so that load weighs on all alike), first paint, median:

| | first paint | ÷ vanilla, same round | compressed | ready memory |
|---|---|---|---|---|
| vanillajs | 80.3 ms | 1.00 | 2.5 kB | 0.49 MB |
| Meltea, mounted | 125.3 ms | 1.43 | 9.6 kB | 0.60 MB |
| Meltea, rendered at build time | 69.7 ms | 0.84 | 12.0 kB | 0.56 MB |
| Melact, mounted | 164.3 ms | 2.01 | 15.9 kB | 0.66 MB |
| Melact, rendered at build time | 72.2 ms | 0.83 | 17.0 kB | 0.60 MB |

Traces of 15 fresh loads each, in turns (headless Chrome, load 6 to 8), agree: first paint 53.6 ms
for vanilla, 46.5 for Meltea (mounted: 78.1) and 48.3 for Melact (mounted: 102.2); at 4× CPU
throttling 92.6, 82.6 (112.6) and 82.0 (139.0); `DOMContentLoaded` 37.8, 28.8 (59.7) and 28.6
(80.4). The `load` event comes later than when mounting (68.8 and 82.0 ms against 61.3 and 82.5),
since the bundle is fetched after the paint. The compressed size grows by the page's markup, the
capture script and the hydration code (`-hydratable` and `resume`): the gzip of the benchmark's
client goes from 11,954 to 14,568 bytes for Meltea and from 20,335 to 21,369 for Melact. The
runner's keyed check and its smoke test, which runs every benchmark with its checks, pass.

Laws ([`test/prerendered`](../test/prerendered)), fast-check in jsdom, on the pages the build
writes for `bench/meltea` and `bench/melact` and on their own clients, loaded fresh for every run
(the shipped `main` modules, with a view or a root component that counts its runs): after random
clicks on the buttons, labels and remove icons, some before the code arrives, the resumed page
shows after every step exactly what the client-mounted page shows; its first input keeps every
element the build sent and creates only what that input creates on a mounted page; and until then it
runs no view and changes no node. Mounting instead of resuming breaks all three, hydrating at
startup breaks the third, building a different first page (a model with a row for Meltea, the app
inside an extra `div` for Melact) breaks the first two, building without `--capture` breaks the
first (the early clicks are lost), and a tool that leaves a newline inside the root breaks the first
two. Native laws (QCheck, `test/laws`) on random shells with decoys (comments naming the id, a
`data-id`, `>` in a quoted attribute, other ids) check that the HTML lands right inside the root and
nothing else moves, that the capture script lands right before `</head>`, and that a filled root, a
missing root and a head after the root are refused; reading comments as tags, ignoring quotes,
taking an `id` without a space before it, accepting a filled root or a late head each break them.

## Types, where dune can give them

`meltea-ppx` has an optional typed pass, `-typed`, for builds that run it as a staged rewriter:
`(preprocess (staged_pps melange.ppx meltea-ppx -- -typed))`. Then the compiler runs the ppx with
its load path, and after rewriting, the pass types the file with OCaml's compiler-libs. It only
reads the types: if typing fails for any reason it does nothing, and a law compiles an app with and
without it and compares the JavaScript byte for byte. Its first use needs types and nothing else
gives it: a view that reads a model field which can change in place (an array, `bytes`, a
`mutable` field, or a type that contains one) gets an alert, `mutable_model`, at that read, because
Meltea redraws only when the model value changes. It works on `.mlx` and `.ml` files alike; the law
compiles TodoMVC both ways.

`melact-ppx` takes the same flag, `(preprocess (staged_pps melange.ppx melact-ppx -- -typed))`, and
both passes are built on one library, `melhole.typed`. The untyped rewrite runs first and is complete
on its own. Where it wants an answer from types it asks a question, `[@melhole.ask n]` on an
expression or an external, and leaves a site, `[@melhole.site n]` on an expression or on an
`include struct … end` around items, together with the function that decides it. After every
rewriter, a file that has a site is typed (an external that is not a function is typed as
`let x : t = assert false`); each question gets the type of the one node that carries its mark, a mark
found twice gets none, and the sites are decided innermost first. Without `-typed` nothing is marked;
when the file does not type, every site stays as the untyped rewrite wrote it and the marks are
removed, so the output is exactly the untyped one. Two readings are provided.
`Melhole_typed.Mutability` says what `===` tells for a type, after expanding abbreviations and
substituting parameters: `Immediate` (int, char, bool, unit, int32, constant constructors, string,
float: JavaScript primitives), `Immutable_boxed`, `Mutable_inside` (an array, `bytes`, a `mutable` or
atomic field, a ref, a `Js.dict`, a `Js.t` with a setter, a `Hashtbl.t`, or a type that holds one) or
`Unknown` (type variables, abstract and open types, OCaml objects, modules, `lazy`). Meltea's alert is
`Mutable_inside`. `Melact_ppx.Typed.component` says whether a type is a component: `Compiled`
(`labels React.props -> React.element`, a `[@react.component]`, whose labels `Typed.labels` reads) or `Of_props` (`props -> React.element`). The
first site: a binding to npm's `Fragment` whose written type does not show a component, but expands
to one of a `Js.t` with `children : React.element`, becomes `let fragment : t = Melact_npm.fragment`.
The reported apps compile to the same JavaScript with and without `-typed`. The dual suite also
runs with a test probe that asks the type of every variable passed to a function and checks that
every question is answered and each variable typed `Immediate` is a JavaScript primitive. A native law checks the classifier and the component reading against their definitions on
generated declarations; 33 mutants of them and of the sites are caught. Typing takes the compilation
of the dual suite's 2170 lines from about 0.45 s to 0.6 s; a file without a site is not typed.

The second site is a cache cell. A cell keeps a value so that what reads it sees the same reference
while its inputs stay; a value typed `Immediate` is compared by value, so the cell buys only the work
of making it again. As React Compiler does not memoize primitives, a `let` of a component (or a step
of its update graph) whose value is cheap and typed `Immediate` is computed on every render without a
cell. Cheap means names, constants, constant constructors, fields, `if` and `match` over cheap parts,
and calls of a fixed list of constant-time functions: arithmetic, `==`, `&&`, `^`, `succ`,
`float_of_int`, `string_of_int`, `fst`, `Array.length`, `Array.get` and the like. A structural
comparison (`=`, `<`, `compare`, `min`, `max`) is cheap only when each operand is typed `Immediate`
too, so `id = event.id` loses its cell and `lines = previous` keeps it. A fold, a filter or a call of
anything else keeps its cell whatever its type, since recomputing it on every render could be slower.
Each such value asks its type, and the operands of its comparisons theirs; once the inner sites are
decided, the component's cells are numbered again without the gaps and `Memo.cells` takes fewer. A
project's own `+` that makes a record is cheap to the syntax but not `Immediate`, so its cell stays. A
law in `test/typed/melact` clicks a parent through both cell paths (the update graph, and cells looked
up by their captures) and counts the child's renders, and reads the compiled cells: five mutants
(any type dropped, none dropped, comparisons not asked, no renumbering, every slot at 0) each break it.
Over bench/classics 16 of 402 cells go, in 13 apps, among them one per row of the event table and the
file tree (`Selected id when id = event.id -> Highlighted`).

The staged, typed stanza is the one `docs/migration.md` recommends and the one the repository's apps
build with: bench/, the 48 apps and repros of bench/classics, the examples and the ratchet's
programs. Over that corpus 26 files are typed (all Meltea's; no Melact file there has a site) and
every compilation types them. The only failures are dune's dependency scans of native executables,
which run the ppx with an empty load path (`Unbound module Program`, `Page`, `Melhole_server`), so
nothing falls back because of Melange. No cross-module fact fires there, since no app calls another
module's component in a row or another module's custom hook: the bundles and counters are those of
`pps`, and a clean build of those trees takes 189 s against 178 s.

## The Rules of Hooks, checked by the type checker

Every hook in `React` carries an alert, `[@@alert hook]`. `melact-ppx` turns the alert off for the
whole file and back on in the branches, loops and callbacks of a component body. A hook called
there is then reported by the OCaml type checker itself, which resolves it through any alias
(`module R = React`, `open React`). It is a warning, not an error, so reason-react code that bends
the rule still compiles.

A project that builds with alerts as errors (`-alert @all`) and calls a hook in a loop on purpose,
the same number of times on every render, opts that site out with the attribute it already writes
for react-rules-of-hooks-ppx, `[@disable_order_of_hooks]`. On an expression it turns the alert off
for everything the expression holds, the hook call itself (`(React.useRef Js.Nullable.null
[@disable_order_of_hooks])`) or anything around it; on a `let` it covers the bound value; on the
`[@react.component]` binding it covers the whole body. `melact-ppx` leaves the attribute in place,
so react-rules-of-hooks-ppx still reads it whichever of the two runs first (it reads the source as
written, in its lint pass), and the compiler ignores it as any attribute it does not know. Only the
call and the `let` satisfy react-rules-of-hooks-ppx too, so write it there in code checked by both.

The whole project opts out with the rewriter's flag, `-hook-order unchecked` (the default is
`checked`): the alert then stays off in every file. Passing `-alert -hook` to the compiler cannot do
this, because the file itself turns the alert off and back on, and an alert attribute in the code
wins over the command line; nor can `melact-ppx` restore the command line's state in the branches,
since OCaml has no attribute for that. Marking each allowed call instead would put the alert on
every hook it does not recognise as one, through an alias, at the top of a component.

A site that opts out is not unchecked at run time. Hooks keep their slots in call order, and each
slot holds the key of its call site: a loop of constant length gets one slot per iteration on every
render. A loop whose count changes fails the render. A hook after the loop finds a slot of another
call site ("hooks were called in a different order"), and at the end of the component the render
counts its hooks against the last one that ran to its end, as React does ("called more hooks" or
"fewer hooks than in its previous render").

`makeProps` is a function, not reason-react's `external … [@@mel.obj]`, and that makes it stricter
in one place. In an `external`, each `_` and each anonymous row such as `[> base ]` in the
type is a variable of its own, so reason-react's `makeProps` does not tie a prop's argument to the
field of the props object: a component whose body closes `[> base ]` to `base` still
takes any other tag from its callers. `melact-ppx` keeps the annotation the user wrote on both, and
reports such a call as a type error.

## Fields an update changes

`meltea-ppx` reads `update` the way Svelte 4 reads assignments. For every message it finds which
model fields the branch can change: `{ model with draft }` changes `draft`, `model` changes
nothing, anything it does not recognise changes everything. It reads `view` the same way: the
fields a record pattern names, or the fields read through `model.field`. Both become bit masks over
field names, and `Program` keeps the fields changed since the last draw. If none of them is one the
view reads, the view is not called at all. No signals and nothing in the user's code: the masks are
generated next to `update` and `view` and passed to `Program` by the compiler. Inside the view,
`===` stays the exact check for what to write.

`subscriptions` is read the same way. After a draw a program asks for the subscriptions again
only when a field they read changed; TodoMVC's `fun _ -> Sub.hash …` reads none, so it is asked
once, at the start. A law counts the calls against the draws after a message that writes the field
they read.

The masks travel between modules without types. Each companion is evidence: the masks and the
function they were found in. At `Program.element ~update:Todomvc.update` the compiler looks the
companion up with `open! Todomvc` over a fallback that says "not analysed", so a module the
compiler never saw, or an `.mli` that hides the companion, still compiles. `Program.track` then
checks once that the companion describes the function in use (`analysed == Todomvc.update`); a
redefined `update` or a different function gets no masks. A wrapper such as
`fun message model -> let next, command = Todomvc.update message model in (next, …)` changes what
`Todomvc.update` changes, and is recognised as such. `update` may start with helper `let`s before
its `match`.

### Remembered values in the view

A `let` at the top of a view, `let shown = List.filter … model.items`, builds a new list on every
call, and a new list fails the `===` of every hole that reads it, so typing in a field made the
list check all its rows although no item changed. `meltea-ppx` knows what such a `let` reads: the
model fields it reaches through `model.field`, the locals of the record pattern and the `let`s
before it. It compiles the `let` to `View.remember memory [| model.filter; model.items |] (fun ()
-> …)`, with one memory per site at module level: when every input is the one the value was
computed from, the old value comes back, the same object, and the holes that read it are not
evaluated. Only a `let` with a call in it that builds no view is remembered, and a view is pure, so
the old value is the value. A law counts how often such a `let` is computed over random messages and
checks it against the number of draws where its fields changed, and that the page is the view.

### Fanout: frequent events that reach a list

The same reading gives the compiler the whole path of an event, with no annotations: a handler
sends a message, the message's branch of `update` writes fields, and a list in `view` reads some of
them, through record patterns, `model.field` and the `let`s before it. When a frequent event
(`onInput`, key and pointer moves, scroll, drag) sends a message whose fields a list reads, every
such event makes the list check all its rows, and `meltea-ppx` says so at the handler, as an alert
named `fanout`:

```
File "todomvc.mlx", line 142, characters 19-44:
142 |            onInput=(fun text -> Retype text)
                         ^^^^^^^^^^^^^^^^^^^^^^^^^
Alert fanout: each input event here sends Retype, which changes editing;
the list at line 187 reads editing, so every input event checks all of its rows
```

Branches of a key handler matched on a literal key (`"Enter" -> Add`) are single actions, not
every key press, and do not count; an `update` or a list the analysis cannot read (a whole model
passed to a function) gives no alert rather than a guess. The alert is a compiler warning, not an
error, and `(handler [@alert "-fanout"])` keeps it quiet where the cost is accepted: TodoMVC's edit
field does that, since its rows show the text being edited. The alert costs no code: it is a local
module whose one value carries the message, and Melange drops it. A native law generates modules
whose branches write random fields, whose views read them through chains of `let`s into lists, and
whose handlers send random messages on input, on keys (with literal branches) and on clicks, and
checks that alerts stand at exactly the handlers an independent model of the path predicts.

### Dead messages and dead handlers

The same reading of `update` finds code that never does anything. A message is dead when nothing in
the file builds its constructor outside its own branch of `update`: no handler, no command of
another branch, no subscription and no `init`. A `Tick` that only its own branch sends again with
`Cmd.after` is dead too, since nothing starts it. A handler is dead when every message it can send
reaches a branch that returns the model as it is and runs no command, `model` or
`(model, Cmd.none)`, also through a `match` or an `if` whose arms all do so. `meltea-ppx` says so
with two alerts, at the constructor and at the handler:

```
File "page.mlx", line 7, characters 2-9:
7 |   | Orphan
      ^^^^^^^
Alert dead_message: nothing in this file sends Orphan: no handler, command, subscription or init
builds it outside its own branch of update, so that branch runs only if another module sends it
```

```
Alert dead_handler: this handler sends only Ignore, which leaves the model as it is and runs no
command: it does nothing
```

`onKeyDown=(fun key -> match key with "Enter" -> Add | _ -> Ignore)` is not dead, since it can send
`Add`. A message sent from another module, as a bridge from Melact does, is not seen; its
constructor takes `[@alert "-dead_message"]` (test/bridge/tally.mlx and examples/halfway do that),
and a handler takes `[@alert "-dead_handler"]`. The alerts cost no code: each is a local module
whose one value Melange drops. In this repository they found one message nothing sends, `Pick` in
the served tests' fixture. A native law generates modules with random cases (or-patterns, a
catch-all, branches that keep the model, write it, send another message by a command, or choose
between both), messages sent by `init` and handlers on clicks and keys, and checks that alerts stand
at exactly the constructors and handlers an independent model predicts; 6 of 6 mutants are caught
(a message sent only by its own branch taken as live, a handler dead when any of its messages does
nothing, a command not taken as an effect, a catch-all ignored, the alert at the wrong place, one
message of a handler looked at).

A message whose branch changes no field, by the masks above, no longer queues a draw: before, it
queued a microtask whose draw did nothing. A dead handler is the extreme case, but the gain is for
every such message, like TodoMVC's `Ignore` on each key that is not Enter: ten of the ratchet's
fixed and random Meltea programs queue 1 to 3 fewer microtasks (keyed edits 21 → 20, selection only
6 → 5, random seed 7 10 → 7), for 22 bytes gzipped. A message that asks for a view transition still
queues its draw. A law sends random messages, some that keep the model, and
checks the number of microtasks queued against a model of the schedule and that the page is the
view; removing the skip, or skipping every message, breaks it.

### Pacing

A program draws at the next microtask after a message, so every click and keystroke is on screen
before the browser paints. Pointer moves, scroll, wheel and drag fire many times a frame; their
handlers run with `Events.pace` set to `Continuous`, and a message sent then waits for the next
animation frame, as in the Elm runtime, so a burst of moves is one draw. A discrete message while
a frame is pending moves the draw to the next microtask. A model-based law sends random moves and
clicks between microtask and frame boundaries (with a stubbed `requestAnimationFrame`) and checks
the number of view calls and the page after every boundary against a model of the schedule.

### Hot reload

A model lives outside the code, so new code can take it over, as elm-watch does. `meltea-ppx`
writes a shape next to `update`: a digest of the type declarations of its module. A program leaves
its model, its shape and a way to stop on its root. `Program.element ~start:Program.hot` (and
`sandbox`) finds the program running on the root, stops it, and starts from its model when the
shapes are the same, or from `init` when the types changed, without running `init`'s commands. With
Vite, `main.mlx` accepts its own updates (`import.meta.hot.accept()`), so an edit runs it again and
the page shows the new view of the old state; meltea/examples/todomvc does this. A stopped program drops
the messages that still reach it. A law runs a program, starts new code on its root with the same
or another shape, and checks the page against a mount of the new view on the carried model or on
`init`, and that the old program no longer draws.

### View transitions on request

`Cmd.view_transition`, returned by an update, makes the next draw run inside
`document.startViewTransition`, so the browser animates the whole page from the old state to the
new one, with no classes and no FLIP code; where the API is missing, the draw is as usual. A law
stubs the API and checks that a transition starts exactly for the draws that follow an update that
asked for one, and that the page is the view after the transitions finish.

## Meltea's update graph

The compiler sees `update` and `view` of a module whole, and links them: for every message it knows
which fields can change, and for every hole of the view which fields it reads. `Program` then does
only the part of a draw that a message can reach.

### What update does to each field

`meltea-ppx` reads each branch of `update` as a small abstract interpreter (`ppx/meltea/fields.ml`).
For every field a branch can touch it finds one of three answers: the field is kept, it is set to
one of a few constants (a constructor without payload, a number, a string), or it is set to
something else. It follows:

- `{ model with f = model.f }`, which keeps `f`, and records built without a base, which name every
  field;
- `let`s of `update` before its `match`: helper functions such as
  `let listed items = { model with items; shown = … }`, whose calls write what their bodies write,
  and model values such as `let next = { model with … } in { next with … }`;
- a `match` on a tuple whose first part is the message, `match (message, size) with`. A case that
  another part of the tuple or a guard decides also counts the later cases of the same constructor,
  and only those.

Joined over all branches this gives a lattice per field (`Fields.lattice`). A field no branch writes
is a constant after `init`. A field only ever set to constants, such as a filter `All | Active |
Completed`, has finitely many values; the compiler notes them for later work on templates per state
and uses nothing of it yet. The masks `Program` keeps are built from this reading, so `Same -> model`,
`f = model.f` and the helpers of the ratchet's generated programs no longer count as "every field".
The fanout alerts read the same lattice, and now also see lists drawn with
`Html.array (Array.map row items)`.

### Holes gated by the fields they read

Each hole of a template in the view gets the bits of the fields it reads, through `model.field`, the
record pattern, and the `let`s before the page. The refresh of the template computes once the bits
that changed since its frame was last drawn (every bit for a new frame) and evaluates the hole only
when they meet its bits, or when a local the compiler cannot follow (a name bound by a `match` arm,
the dispatch, a value read from the whole model) is not the one it was:

```ocaml
let __melhole_open = Program.opened __melhole_frame.slot_0 __melhole_changed in
...
if __melhole_open land 0x40000004 <> 0 then
  (match changed_model with Unchanged -> () | Changed -> View.write_sole_text hole (string_of_int model.tick))
```

A hole that holds a nested template, a loop or `Html.memo` has no guard of its own, because the code
inside it writes frame slots; its gate is the union of what everything inside reads, so a message
that reaches none of it skips the whole subtree without evaluating any guard in it. A hole whose
guard is already exact (a field from the record pattern, a remembered `let`) keeps its guard alone.

Gates are put only on templates of the view's page and of its `let`s, not inside functions. A row
of a compiled loop is drawn on the loop's own schedule (items and projections), not every time the
fields it reads change, so the bits since the last draw say nothing about its frame.

A gate that no message of the module's `update` can close is not emitted. On the benchmark every
message writes `rows` or `selection`, and its one loop reads both, so bench/meltea compiles as before.
A field that is never written is never in the bits, so a hole that reads only constants is evaluated
once, at mount, and never again, with no guard compared.

### Program slices

A view is split into the `let`s its page reads and the statements it does not (`let () = log …`,
`e; …`). The page part becomes the slice, a function of the changed bits and the model; the view
calls it with every bit:

```ocaml
let __melhole_slice_3 __melhole_changed model = let query = model.query in <main …> … </main>
let view model = let () = Counters.bump Viewed in __melhole_slice_3 (-1) model
let __melhole_slice_view = Program.Sliced { analysed = view; draw = __melhole_slice_3 }
```

`Program.track` checks once that the slice describes the view in use, like the other companions.
The view mounts the page; after every message `Program` calls the slice with the bits the messages
since the last draw wrote, so the view function itself is not called again, and the slice evaluates
only the holes those bits reach. A view whose statements read a `let` of the page is not split.
Rendering is pure, so a statement that is skipped and a hole that is not evaluated show what they
showed. The slice is emitted only when it gates a hole or skips a statement.

### Laws and measurements

- `test/slice`: random messages, clicks and batches against a view with a record of eleven fields,
  `let`s of each kind (a field, a pair made on every draw, a function that reads a field, a remembered
  filter, a value of the whole model), nested templates in `match` arms whose binders shadow a `let`,
  `Html.map` over a field, a loop and a constant field; after every draw the page equals a fresh mount
  of the model. A second property switches the nested templates often. A counted law checks that four
  holes are evaluated once at mount and then exactly at the draws after a message whose write set
  contains a field they read, the constant one never again; and a sliced view is called once, to
  mount, while its page follows every message.
- A QCheck law (`test/laws`) generates `update`s whose branches write fields directly, through a
  helper, through a model-valued `let`, in both arms of an `if`, or not at all, over a message or a
  tuple, and checks every branch's write set and the joined lattice against a model of the code.
- Mutants, each caught: a slice that skips a hole it should refresh, a wrong mask bit for a pattern
  field and for a model field, a kept field taken as written, a new frame narrowed like a mounted
  one, a match-arm binder taken for the `let` it shadows, a helper call taken to write nothing, a
  case decided by another part of the tuple taken as total, a gate that ignores the locals it cannot
  follow, a value made on every draw taken as exact, a slice that keeps the statements; and for the
  lattice a field kept in one branch and written in another taken as set, the constants of two
  branches joined to one, the base of a record update ignored, a helper call or a model-valued
  `let` taken to write nothing, `f = model.f` taken as a write, a match on a tuple not read, and the
  `else` of an `if` dropped.

On the ratchet's Meltea runs (`test/ratchet/meltea`), whose view counts its calls and its holes:

| Run | view calls | hole evaluations |
|---|---|---|
| keyed edits | 31 → 12 | 30 → 13 |
| selection only | 8 → 2 | 7 → 3 |
| twelve random programs, total | 198 → 80 | 185 → 88 |

The view calls left are the mount and the calls of `summary`, which `Html.memo` makes when the items
change.

On js-framework-benchmark every message of bench/meltea writes `rows` or `selection`, and its one
loop reads both, so no gate is emitted and its code is the base's but for `Program` and sharper
masks (a replace now writes four fields, not every field); its script times do not move. Sizes,
gzip: bench/meltea +61 B, for `Program`'s slice and the masks; the server-rendered page's client
+84 B, where the counter's clicks now skip the hole of the 1,000 rows without building the loop.

## Components without hooks

By the Rules of React every hook is named `use…`, so `melact-ppx` sees whether a component's body
can call one. One rule (`Melhole_compiler.Hook_name`) decides it everywhere, as React's own lint
does: `use`, or `use` followed by anything but a lowercase letter (`useState`, `useEffect1`,
`use_thing`), is a hook; `user`, `useless` and `userAgent` are not. A component that calls none is a function of its props: it compiles to
`View.pure`, a child that keeps the component's identity and props and nothing else. The same
component with the same props is left as it is, new props re-render it, and another component in
its place mounts afresh, as React does. Only components that call hooks get an instance with hook
slots, effects and a place in the scheduler. A dual test checks the remount against React 18:
replacing one hookless component by another with the same output resets the state below it.

The rule needs the converse too: a function that calls a hook is a hook, and runs on every render.
A plain function's call is a value the compiler may cache by its arguments, so a `whenChanged(value)`
that calls `useRef` and `useEffect1` would skip its hooks on a render with the same value and the
runtime would find them out of order.

Under `staged_pps … -typed`, where a call of another module's function reaches its `.cmi`, the name
does not decide it: every top-level or module-level function that calls a hook (by its name, or by a
fact) gets a hook fact whatever its name, and every decision that read the spelling reads the fact
instead: whether a call may be cached, whether a component calls hooks, the steps of the update
graph and the slots of a hook's own fact. A chain `leaf → middle → outer` gets its facts in one
pass, in the order of the file, also through its modules (`Inner.deep`) and through `.cmi`s
(`Leaf.value → Middle.value → Chained.make`). A function whose hooks cannot be counted (a hook in a
branch, inside an expression) is marked `[@melhole.hook_uncounted]`: it is still a hook, and a
component that calls it renders whole. Without `-typed` melact-ppx makes it an error at the first
hook call of a function named otherwise, with the name to rename it to (`useWhenChanged`). A
component (`[@react.component]`, or a function named `make`), the props builders the component
rewrite makes, the wrappers it makes for npm's React hooks, and a value whose name starts with `_`,
which nothing calls, are exempt.

### Spliced into the caller

Where a hookless component is the row of a `map`, `melact-ppx` splices its body in: the props
become `let`s and the body joins the caller's template, so a list of such rows compiles to
`View.rows` with one template and no child per row. In a child slot of a DOM element it stays a
component. Spliced there, its DOM writes would happen in its parent's pass instead of the next
round, before the render of a later component that reads layout (`offsetTop` of a ref): each such
read then forces a layout. In an event table, sorting went from 2 layouts to 4 and from 73 to 106 ms.
An element that flows as a value (passed to `render`, returned from a branch) keeps the component
too, since two places of one component must keep its state when they swap. The
body is spliced only when no name it reads is shadowed where it lands, it takes required labelled
props and no `children`, and `React.memo` carries no comparison of its own. On the keyed benchmark
creating 1,000 rows went from 20.7 to 16.6 ms and 10,000 rows from 193.9 to 179.0 ms.

Across modules the body travels in the component's signature. When a file's top-level `make` can
be spliced, `melact-ppx` puts it, with a format version, on the `external make` it emits, as the
attribute `melhole.inline`, a function of the labelled props and a last `()` (format version 2: the
compiler checks that a function takes a positional parameter, so a component without props needs one
under `staged_pps`); names of the file that the body reads (values, constructors, fields,
types, modules, each in its own namespace) are written as paths of the module itself. The attribute
reaches the `.cmi`. A caller compiled under `(preprocess (staged_pps melange.ppx melact-ppx))` has
the dependencies' `.cmi` on its load path: at `<Row …/>` it finds `Row.make`, reads the attribute,
replaces the module placeholder by `Row` and splices the body as for a component of its own file.
Under `pps` the load path is empty and every call stays a call; a file with `open` or `include`, a
parameter named like a value of its file, an older format version or a shadowed name keep the call
too. A law runs one app of four files three ways, reason-react with React 18, Melact under
`staged_pps` and Melact under `pps`: every build shows what React shows through random reorders,
clicks and prop changes, children's state stays with its key, and the `staged_pps` build calls no
spliced component, the `pps` build calls them all. Accepting any format version, ignoring a shadowed
name, or not writing the module's own names as its paths each break it.

### Props read through their fields

A component compares its props with the ones of its last render, each with `===`. When the body
uses a prop only as `p.f` (never `p` itself, never rebinding it), the compiler compares the fields
it reads instead of the record: a parent that builds a fresh record with the same title and count
on every render, as code that maps server data does, no longer renders a child that shows only the
title and the count, and a prop the body never reads is not compared at all. React compares props
by reference and cannot do this. The fields are read where the component is compiled, so a
component of another module gets it too. A law makes a parent build a fresh three-field record on
every change: a child that reads two fields renders only when one of them changed, a child that
passes the whole record to a function renders on every change and shows the third field, and a
child whose prop default reads a field follows it; comparing the record whole, or treating a whole
use as a field use, break it.

The same holds for a compiled list. A loop's rows are refreshed when one of its outer inputs
changes, the values of the component the rows read. A record the rows use only as `r.f` counts by
those fields: in the keyed benchmark the rows read `state.selection`, so updating every tenth row
or swapping two, which make a new `state`, no longer project all the other rows again. A name a row
reaches through a `let` of the component, or uses whole anywhere in the row, stays a whole input. A
dual law reads one record three ways (a field, a let of another field, a function given the whole
record) through random changes; refining through the let, or treating a whole use as fields, each
break it.

## Values written in props

reason-react code writes closures, style records, arrays, tuples and child elements straight into
the props of the components it renders, and each render makes them again, so the child sees new
props although nothing it shows has changed. In a component with an instance, `melact-ppx` caches
each such value on what it captures, as React Compiler does: `Free.captured` reads the free
variables, a closure's body counting as run when it is called, and the value is kept in the
instance's cells while they are the same (`===`). The prop becomes `let found = Memo.lookup2 cells
at index setCount in match Memo.kept found with Some kept -> kept | None -> Memo.store cells (at +
2) found value`, which allocates no closure: the kept branch is typed first and `found` is invariant
in the value's type, so the type the prop expects reaches `value`, and the bare constructors and
labels of a type declared in a module that is not opened resolve as they do in reason-react (a thunk
`fun () -> value` passed to a function would lose that type, and such code would not compile). A
value that calls a hook, or reads mutable state while rendering, is left as written. Hole guards
already skip a child whose reads did not change, so the cache pays when a hole is evaluated again
and the child's props are equal anyway: a derived value that came out the same, or several children
in one hole. A dual law clicks through closures and state changes against React 18; two Melact laws
count the child's renders, and mutants that always or never hit the cache, or cache a value that
reads a `ref`, each break one. A regression test renders a child whose props use the bare names of
another file's record and variants, in records, constructors, tuples, arrays, lists, and closures
that return them, read fields or match on them.

The same cache keeps the `let`s of a component's body. A closure is always kept on what it
captures. A computed value is kept only when `Frozen` finds that the rest of the body just reads
it: in JSX, a hook's dependencies, a `match`, a field, or a library function known not to change
its argument (`List`, `Belt.Array.keep`, `Js.Array.map`, …); `let total = ref 0` followed by
`total := …` is computed on every render. A kept `let` carries `[@melhole.cached value]` until the
scope traversal records `value`, so a loop whose row function is such a `let` still compiles. Two
Melact laws count the computations, and mutants that ignore `Frozen` or keep no `let` break them.

### State set while rendering

React's way to adjust state when a prop changes is to set it while rendering: the component renders
again at once with the update, before any child, at most 25 times. Melact does the same: a setter
called by the component that is rendering marks it to render again, any other setter called while
rendering still throws. An effect queued by the attempt that set the state takes the next attempt's
closure, whatever its dependencies, so it sees the last render, as React's does. A dual law follows
a prop through random changes: the text and what the effect saw match React; a mutant that keeps
the first attempt's effect breaks it. A component that sets its own state on every render throws
"too many re-renders", as React does.

### Deferred values

`useDeferredValue` gives the render that changed its value the value it showed before, and asks
for a render of its own in a later task, where the deferred value catches up, as React's background
render does without interrupting it. A keystroke in a search field paints at once and the long list
that reads the deferred text renders in the next task; several keystrokes before it runs catch up
once. `act` runs that work too, as React's does. A dual law logs every render's pair of text and
deferred text through random changes and finds React's two renders per change; the hook that
returned its value at once breaks it. On the corpus's playlist search Melact went from 1.14 to 1.21
times React's time to 0.75 to 1.07.

### Reading layout while rendering

React renders every dirty component first and writes the DOM afterwards, in its commit, so a
render that reads `offsetTop` or `getBoundingClientRect` sees a clean layout and costs nothing
extra. Melact writes a component's holes as soon as the component renders, and its children render
inside that write, so the next component that reads geometry forces the browser to lay out the
page again. A user team's table read `offsetTop` in each row's render: Expand all on 400 rows took
401 layouts under Melact against 4 under React; reading it in a layout effect instead, which Melact
runs after all the dirty instances are written, made Melact faster than React there. Ref callbacks
wait the same way: a placed ref is queued and gets its element when the outermost `View.mount` or
`View.patch` ends, or, in Melact, after a flush's renders and before its layout effects, so a
callback sees the whole tree, as in React; a dual law reads the number of rows from each row's ref.
A flush now renders in rounds. A round renders every dirty instance that has no dirty ancestor,
in document order, and only then writes them; instances made dirty by those writes (a context's
consumers, children with new state) form the next round, still before refs and layout effects, while
state set during the writes (a ref called with null) waits for the next pass, as React's commit does.
So the user team's rows, which read `offsetTop` and re-render through a context, now cost one
layout. A dual law counts DOM writes from inside each row's render and finds the same count in all
of them under React 18 and under Melact; a mutant that writes each instance right after rendering it
breaks it. A component that re-renders because its parent passed new props is put off to the next
round too (unless its render is pure, see "The update graph"), so rows given new props by their parent also all render before any of them writes; a
pass that put any off sorts its effects into the order of the tree, children first, as React runs
them. Two dual laws check both, and a mutant without either fails one. A component without hooks
has no instance and still renders inside its parent's write. Only instances of the same round count as dirty ancestors: a component whose own
state waits for the next pass, hidden from its dirty parent by a memoized one in between, must not
hold back the context consumers under it, or the rounds never end. A dual law sets the state of
such a component together with the context above it.

`MelactDebug.warnLayoutReadsInRender ()` wraps the layout getters and methods of the DOM
(`offset*`, `client*`, `scroll*`, `innerText`, `getBoundingClientRect`, `getClientRects`,
`getComputedStyle`) and warns once per component and property when one is read while a component
renders or its holes are written; components are named by their module path (`Main.Row.make`). A
Melact law reads layout in a body, a hole, a layout effect, a ref callback and a handler, and expects
a warning for the first two only; mutants that ignore holes, warn every time, or attach refs at once
each break it. Rendering is
meant to be pure, and React's docs say the same; this is the one place where code that bends the
rule costs more under Melact.

## The update graph

A render is a function of what React lets it read: props, state, context and the values of hooks.
`melact-ppx` reads every component body for two facts it can use at build time: whether the render
reads anything else, and, for each value the body computes, which of those sources it comes from.
Neither needs annotations or signals in the user's code; both come from the reason-react source as
it is (`ppx/melact/graph.ml`).

### Pure renders

A render is pure when, evaluated now, it reads nothing a DOM write or another render can change: no
`r.current`, `r.contents` or `!r` of a ref it did not make itself, no assignment to one, no loop, no
`Js.Date` or `Js.Math.random`, no getter called with `()` alone (`dom_writes ()`), no method call
and no hook the compiler does not know. A ref made by the same render (`let matched = ref ...` in a
`useMemo`) may be written and read: that is local mutation, which React allows. A function's body
counts as run while rendering (a row function, a `useMemo` or `useState` initialiser, a let-bound
helper) unless the function is a JSX prop or the callback of an effect, of `useCallback` or a
reducer: those run when the user or React calls them. Calls to other functions are taken as pure, as
the props cache above already takes them. The answer goes into the component's definition,
`Component.pure` or `Component.make`.

The argument of `useState` or `useRef`, its initialiser included, and a reducer's initial state are
evaluated on every render, but only the first render keeps them: a later render that is skipped
loses nothing. Reads there do not make the render impure: `React.useRef(Fetch.AbortController.make())`,
`useState(() => Js.Date.now())`, a ref's `current`. Writes still do: an assignment to an outer ref, a
field set, a method call or an unknown hook.

Rounds exist for renders that read the page (see "Reading layout while rendering"): all of a round
render before any of them writes. For a pure render that ordering cannot be seen, so the scheduler
drops it where it costs work:

- A pure child given new props renders at once, inside the parent's write, when the parent patches
  its children in document order (a template's holes, or a list patched in place, which now goes
  from the first row) and no component that may read the page is due to render later in the same
  flush. A list that patches from its last row sets `View.patch_order` to `Last_item_first`; one
  that shuffles or picks the rows a selection changed sets it to `Out_of_order`; a child reached
  under either, or while an impure component waits for a later round, is put off to the next round
  as before, so that its writes stay behind those reads. (Rendering it at once there cost eventtable's selection one forced
  style recalculation more per key: its inspector wrote its portal before the rows read `offsetTop`.)
- A round whose dirty instances are all pure is one pass in document order. An instance whose
  ancestor rendered earlier in the pass comes after it: skipped if the ancestor's write reached it,
  rendered with its current props if not. A tree of readers of one context renders in one round
  instead of one round per level, and the page is walked once to order it instead of once per level.
- Effects need sorting into the order of the tree only when an instance that queued effects
  committed after one of its ancestors in the same pass. The scheduler now notes exactly that (it
  keeps the instances committed in the pass and looks up the ancestors of the next one) and sorts
  only then; before, any put-off child forced the sort, a walk over the whole document.

An impure component that reads a context renders, when the context changes during a flush's
writes, right where its provider is patched: before the provider's subtree is written, so it reads
the page as the update found it, as React's render phase does; the scheduler keeps the result and
writes it in its round, unless new props or new state arrive first. The event table of the corpus,
whose rows read `offsetTop` and the selection from a context, forced 30 layouts over its scenario
and now forces none (React 18: 4, in its layout effects), and the ratchet's generated programs go
from 103 forced layouts more than React to 96. Components given new props by a parent's write
still render after that write; doing better needs a refresh that hands children their props before
it writes, which is not built yet.

A root rendered inside a discrete event now runs its passive effects at the next microtask, as React
18 runs those of a commit in its sync lane, instead of after the next paint. Found while measuring:
the app benchmark's first click on a row, after mounting with a click, raced the mount's effects.

### Sources and masks

The sources of an instance are numbered at build time: its inputs (each prop, or each field of a
prop read only through fields), then its hook slots in order (slot 0 is the instance's memory), then
its context reads. The body is read as steps (a hook called on every render: `useState`,
`useReducer`, `useRef`, `useId` or a known custom hook; a context read; a memo or callback; an
effect; a statement; a let) and the expression it returns. Each step gets a mask, the bits of the
sources it reads, through the lets before it:

```ocaml
let theme = React.useContext theme_context in               (* the context's bit *)
let fold, setFold = React.useState (fun () -> bulk.fold) in (* fold: the cell's bit; setFold: none *)
React.useEffect1 (fun () -> setFold (fun _ -> bulk.fold); None) [| bulk.generation |]; (* bulk's bits *)
let label = item.title ^ theme_class theme in               (* item's bits and the context's *)
<li className=(label ^ ...) ...> ... </li>                  (* label, fold, highlight, item, ... *)
```

The runtime knows which sources changed: a state cell's bit when its value differs from the one the
last render read, a context's bit when its provider's value changed (a provider keeps its readers in
a `Map`, each with the bits its value is to it), the bits of the inputs that differ when a parent
patches a child. Before the render, `Instance.changed ()` holds them: `Bits` of the sources that
changed, or `Every` when that is not known (a mount, a boundary, a deferred value catching up, a
component that set its own state while rendering). The body then runs only the steps whose mask
meets them, every step for `Every`:

```ocaml
let theme =
  let found = Melact_runtime.Memo.graph memory 1 changed 512 in   (* the context's bit *)
  match Melact_runtime.Memo.kept found with
  | Some kept -> kept
  | None -> Melact_runtime.Memo.store memory 1 found (Melact_runtime.Instance.consume_source ... (Bits 512) ...)
in
...
(match Melact_runtime.Instance.reaches changed 24 with Unreached -> Melact_runtime.Instance.skip_hook () | Reached -> React.useEffect1 ...);
...
match Melact_runtime.Instance.reaches changed 679 with
| Unreached -> React.of_child Melact_runtime.Instance.unchanged       (* nothing the view reads changed *)
| Reached -> <the template>
```

A let or a context read keeps its value in the instance's memory, a memo or an effect whose
dependencies read no changed source is passed over without evaluating them (`skip_hook` moves the
slot cursor on), and when the returned expression reads none of the changed sources the render
returns `Instance.unchanged` and the instance's holes are not touched at all: a context or a prop
that only an effect reads costs the effect's comparison and nothing else. Hooks called on every
render and statements always run, so hook slots, render-phase logs and `useEffect` without
dependencies behave as before. A value a later statement may change in place (`Frozen`) is made on
every render, and so is a binding annotated as polymorphic (`let toOpt : type a. a selected -> a list
option = …`), as written, since a value from a cell is monomorphic.

A body the compiler cannot read as steps renders whole, as before: a hook it does not know
(`useSyncExternalStore`, `useDeferredValue`, a custom hook without a fact), a hook inside an
expression, `open React` with bare hook names, more than thirty sources, or an impure render.

### Refs

`melact-ppx` sorts the refs of a body by where they are used. A ref read only in effects, handlers
or callbacks leaves the render pure, as before. A body whose only read of the world is the
`current` of a ref it made with `useRef` reads the page (`Graph.Reads_the_page`): an element it
measures, or a value an effect or a handler left there. Any write to a ref while rendering, the
`current` of a ref it did not make (a prop, a forwarded ref, a module's), a reference cell, the clock
or a getter keep it impure. A component that reads the page is scheduled as an impure one: it waits
for its round, so it reads the page after the writes before it. It keeps its update graph, though:
a step whose value may read mutable state runs on every render, and so does every step made from
it, while the rest are masked as in a pure body. Before, such a component rendered whole.

The `offsetTop` reads of the event table and the ratchet's `Measure` and `Measured_row` are of
this kind: these are the components "props before writes" would render ahead, and only these, since
rendering a component twice that writes a ref while rendering is not safe.

Laws: the QCheck law of `test/graph` generates bodies with a ref they made, read or written while
rendering or later, and shadowed by another value of the same name; a body reads the page exactly
when its only read of the world is such a read. Two dual laws, under React 18 and Melact: a
component shows a ref a handler adds to through a let, through any changes of its own state and its
props; rows that read the page through their own refs, all given new props by their parent, see the
same count of DOM writes, as React's render phase sees them. Mutants, each caught: a read of an own ref taken as pure, a shadowed ref still taken
as its own, a step that reads mutable state masked as reading nothing, and a component that reads
the page scheduled as a pure one.

### Across modules

The graphs of a parent and a child are linked at run time, not through types: the parent's patch
gives the child the bits of the inputs that changed, and the child's own graph, compiled in its own
module, does the rest. That works under `pps`, through an `.mli` and across libraries.

What a module boundary hides is a custom hook. A top-level `useX` whose body writes nothing of the
world and calls only React's hooks and known custom hooks at its top level gets a fact on its pattern,
which reaches the `.cmi`: `[@melhole.hook (4, slots, [label…], [argument…], page)]`, a format version,
the hook slots it takes on every call, the labels whose hooks it calls, the arguments it calls only
after the render (`` `Position 0 ``, `` `Label "onDone" ``), and whether it reads the page while it
renders (`` `Read ``: the `current` of a ref it made, as a `usePrevious` returns). A component that
calls a hook that reads the page reads it too, and what the hook returns is made again on every
render. A
component that calls it, in the same file or, under `staged_pps`, from another module (read with
`Env.lookup_value`, as `melhole.inline` is), keeps its purity and its graph: the call is a step that
runs on every render, and the hook's state cells are numbered after the component's slots before
it, as the runtime numbers them. Without the fact (under `pps`, behind an `.mli` that hides it, or an
older version) the hook is unknown and the component renders whole, as before. melact-ppx's bindings
to npm's React hooks are such custom hooks too.

A hook can be given to a custom hook: `use(~useMemo, …)` calls `useMemo(…)`, and
`use1 = (…) => use(~useMemo=React.useMemo1, …)` picks it. `use`'s fact names the label once per
call of it, `(4, 2, ["useMemo"], …)`; a caller that passes React's hook, a custom hook with a fact or
a hook given to it under its own label adds that hook's slots, so `use1` gets `(4, 3, [], …)`. The
runtime numbers the slots as they are called, through the parameter as through a name.

A data hook takes the code that fetches: `use(…, fetch, deps)` calls `fetch` only in its effect. A
parameter every use of which is in an effect, a callback, a reducer or a JSX handler, or handed to an
argument another hook calls later, is in the fact's last list, so `use`'s fact holds `` `Position 0 ``
and so does `use1`'s, which hands it on. A component that passes a function literal there does not
run its body while it renders: `use1(deps => Request.make() ++ deps[0], …)` stays pure though the
body calls a getter with `()`, as an effect's callback would. A hook that calls the argument while it
renders, or keeps it anywhere else, leaves it out, and its body is read as running.

A local name for a hook counts as that hook: `let useEffect3 = useLayoutEffect ? React.useLayoutEffect3
: React.useEffect3` (an `if` or a `match`, Reason's ternary) whose branches are all hooks of the same
slots, or `let useMemo2 = useMemo` for a hook parameter. Branches of different slots give no fact. A
`let` that binds a hook's name to anything else hides the hook or parameter of that name, and a call
of it is unknown.

A name says a hook, not a type: a flag `~useLayoutEffect=false` read in a dependency tuple, or passed
on as `~useLayoutEffect?`, is a hook-named value, and from the syntax alone it could be a hook called
elsewhere. Such a value leaves the fact uncertain. Under `-typed` the uncertain hook and each value are
marked; once the file is typed the fact is given when every value's type is a named type or a
JavaScript object (`bool`, `bool option`), and not when one is a function or a type variable. The fact
is then on the pattern before the file is compiled, so it reaches the `.cmi`. A hook that calls an
uncertain hook of its own file inherits its values. A component in the same file as an uncertain hook
does not wait for the types: it renders whole, as without `-typed`.

### Why a component renders whole

`-melact-explain` (in the `pps` or `staged_pps` of a `melange.emit` or library) makes melact-ppx
tell, on stderr in the compiler's format, what it made of every component and custom hook, at the
place that decided it:

```
File "Feed.re", line 12, characters 18-38:
melact: Feed.make is Component.make and renders whole on every update: calls Api.request with (), read as a getter of the world
File "Feed.re", line 3, characters 2-40:
melact: useFeed has no hook fact, so a component that calls it is Component.make: calls React.useState inside an expression, …
```

A component is `Component.pure` or `Component.make` (with the first read of the world, write, hook
without a fact or construct melact-ppx does not read), and then has an update graph of so many steps
or none (with the hook, the value or the count of sources past 30 that stopped it). A custom hook
has a fact with its slots, or none and why. A component that calls a hook of another module without
a fact names the hook; that module's own explanation says why it has none.

### Laws and measurements

- A QCheck law (`test/graph`) builds random bodies from pure pieces and reads of the world (a ref's
  `current`, `!r` of an outer ref, `Js.Date`, a getter, an assignment, an unknown hook, a method
  call) placed while rendering or in a handler, effect, callback or reducer, with render-local refs
  and a known custom hook, and checks that a body is impure exactly when a read of the world runs
  while it renders, or a write runs while it renders at all, reads in the arguments of `useState`,
  `useRef` and a reducer's initial state included. Treating JSX props as run now, ignoring
  `.current`, taking `useMemo`'s function as run later or allowing getters each break it, as do
  taking a read in `useState`'s argument as impure, allowing a write there, keeping `useMemo`'s
  function only for the first render or taking a reducer's initial state as kept by every render.
- Dual laws, under React 18 and Melact: a tree of pure components that read a context and pass a
  prop down, through random context changes, new props and keyed moves in one batch, shows every
  change and runs effects children first in the order of the page; a component with a state cell,
  a reducer, a context, two props, lets, a memo, a callback passed to a memo child and effects with
  and without dependencies shows, computes and runs what React does after any batch of changes to
  any of its sources; a pure component given new props in the same update as components that read the
  page writes only after they rendered, so they all see the page as it was; a root rendered inside a
  click runs its passive effects at the next microtask.
  The existing laws of rounds (all render before any writes, effects children first) hold.
- A Melact law counts renders and page walks: a context read by a tree of pure components three
  levels deep renders every reader once per change and walks the page once.
- Under `staged_pps` a component of `test/xmodule` that calls another module's custom hook is
  compiled with its graph, under `pps` it renders whole, and both show what React shows.
- Mutants, each caught: rendering pure children at once whatever the patch order, patching in place
  from the last row unmarked, dropping the ancestor check before effects, taking every render as
  pure, rendering a pure child at once while a component that reads the page waits, a fused pass
  without document order, no fused pass, deferring a root's passive effects; a
  kept value that ignores its mask, a context read without its bit, effects that never run again,
  a view whose mask reads nothing, hook slots numbered from 0, input bits shifted by one, a
  provider that drops its readers' bits, a patch that drops the changed input bits, a let whose
  bits are not passed on; a custom hook's slots counted one short, a fact of another version accepted.

Measured against main (`8526b22`) on a machine other sessions were benchmarking on too. The app
benchmark (4× CPU, 7 loads, Melact's script and task ms): collapse all 50.9 and 83.8 → 35.8 and
70.9, expand all 36.9 and 174.5 → 28.0 and 164.8, clear search 32.9 and 111.3 → 31.7 and 106.1; the
other operations stay within run-to-run noise. Of that, the scheduler's part (pure renders, fused
passes, the effect sort only when needed) is nearly all: measured alone on the earlier base it took
collapse all from 52.2 to 35.1 ms of script, and the masks then took it to 33.4. The corpus (eight
apps, 1×, three runs) moves from a geometric mean of 0.849 times React's time to 0.857, within its
noise; the steps where Melact was slowest improve: jsontree search typing 1.21 → 1.08 and collapse
all 1.17 → 1.09 (one round instead of one per level), logs live batches 1.14 → 0.66, appending
batches 1.12 → 0.90, pausing follow 1.47 → 1.08. Two steps measured worse: jsontree hover
0.34 → 0.51 and chat reply in thread 1.09 → 1.40 (reruns: 0.74 and 1.01 before, 1.05 and 1.16
after). js-framework-benchmark's rows are hookless and have no instance: 1.08 → 1.11 of vanilla, run
to run.

The masks save less than the scheduler work did: profiles of these apps spend little in hook calls
and guards, and much in ordering instances by the page and in rounds; skipping a context read, a
memo or an effect's dependencies is a few comparisons per instance.

### Walking the page

A round renders its instances in the order of the page, and a pass whose children committed after
an ancestor sorts its effects into the order of the tree. Both used to ask the DOM: a handful of
instances by `compareDocumentPosition`, more with a `TreeWalker` from their common ancestor, so a
keystroke that put off every row of a long list walked the whole list. The writes that put the
instances off already reach them in the page's order, so the scheduler now keeps that order instead
of finding it again:

- `Instance.reached` holds the instances a round's writes put off, newest first, while the order the
  writes reached them is the page's. A child reached in document order joins it; a child reached
  under `Out_of_order` (a shuffle, a selection's picks) drops it to `Out_of_page_order`, and the
  next round falls back to the walk.
- A list that patches from its last item (a keyed list or an array of children patched in place,
  each item placed before the next one) sets `View.patch_order` to `Last_item_first` and tells the
  scheduler through `View.item_visits` when it starts, before each item and when it ends
  (`Opened`, `Next_item`, `Closed`). The scheduler moves what each item reached, in the page's
  order, in front of what the items after it reached, and when the list ends puts the whole behind
  what was reached before the list. Lists inside items nest as a stack. The listener is a no-op until
  `melact.runtime` sets it; Meltea never does.
- The next round takes that order as it is when every instance it renders is in it, without
  touching the DOM. Readers of a context that rendered ahead at their provider's patch go last,
  as before, and are not ordered at all: they write in any order, since all of them already
  rendered.
- While the order holds, the effect sort runs only when effects were queued after a write put an
  instance off in the same round (`putting`), the one case left where an ancestor's effects can
  come before its children's; out of the page's order, or with renders made ahead, it runs as
  before.

Laws:

- A Melact law (`test/memo`): one keystroke on a page whose rows read their own `offsetTop` and the
  selection from a context, with a debounced effect, then a pick that gives two rows new props and
  all of them a new context value. The DOM steps it takes (`TreeWalker.nextNode`,
  `compareDocumentPosition` and `contains`) on 2,000 rows are at most 16 more than on 200 rows; they
  are 0 on both. On main they were 601 and 6,001.
- A dual law under React 18 and Melact: memo components that read their own `offsetTop`, two to
  an item of a keyed list written either as `Array.map` (a compiled loop) or as `Array.init` (a
  list built at run time), render in the page's order and show what React shows after random
  shuffles, drops and new props.
- Mutants, each caught: laying a list's groups out last item first, keeping a group in the order
  it was reached, a list that does not mark its items, and `Last_item_first` taken as
  `Out_of_order`.

The ratchet's generated programs walk 28 nodes more than React over their scenarios, from 155; the
scenario of rows of components without hooks before a layout read walks none, from 16, and the
controlled field with a debounce and a popover 2, from 15. The event table still walks 84,356 nodes
(305,503 on main before the first step of this work): what is left orders rows whose state their
own passive effects set, which reach the next pass as state, not through a write, and sorts the
effects of an app whose children were put off after its own effects were queued. Ranking the page
once per flush, or a key kept on each instance at mount and on keyed moves, would take those too.

### Not yet: props before writes

Rows that read the page and are given new props by their parent still cost a forced layout per
level: the parent's write changes the DOM, and the child, put off to the next round, reads
`offsetTop` after it. React renders the whole tree first and commits afterwards. Readers of a
context already render ahead at their provider's patch, before the provider writes; doing the same
for props needs a render phase in the compiled refresh:

1. `melhole/compiler/element.ml` emits, for a template with component holes, a `prepare` beside its
   `refresh`: it evaluates the guards of the component holes only, compares them with the stored
   values without storing, and for each changed one calls `View.prepare` with the new description
   and the hole's live state. Nothing is written and no guard cell moves, so `refresh`, which runs
   after it, still sees the change.
2. `View.prepare` is a read-only reconciliation beside `patch`: a template's site against its live
   state, a list's keys against its live keys (a plan, no moves), and a host's own hook at the
   leaves. In Melact, the hook of an impure instance whose inputs changed renders it ahead and keeps
   the result (`Prepared`, as a provider's readers are), then prepares that result's own component
   holes before returning, so grandchildren render ahead too. Pure instances and new rows are
   skipped: their renders cannot see the page or see it empty.
3. The parent's round then writes as now; a prepared child is written with its kept result in the
   next round and is dropped back to a plain render if new state or props reach it first, as
   providers' readers are now.

What it must keep: hole expressions run twice (once to prepare, once to write), which is safe only
because renders are pure apart from the page reads this exists for, and costs a second evaluation
of every component hole that changed. Laws to add with it: the dual law that children given new
props by their parent all render before any of them writes must hold with the rounds removed for
them; the ratchet's "rows reading offsetTop, sorted and selected" and the generated programs'
Measure and Measured_row must reach React's forced layouts; mutants: a `prepare` that stores guard
values (holes stop updating), a `prepare` that writes, a prepared result kept after new props.
The components to render ahead are those `melact-ppx` now finds reading the page (see "Refs"); an
impure one that writes a ref while rendering waits for its round as now.

### Not yet: empty instances without a marker

An instance whose output has no nodes inserts an empty text node to hold its place (`commit`,
`Marker`), so that a render of its own, later, knows where to put what it shows. React keeps that
place in its fibers and finds the next host node from the fiber's siblings (`getHostSibling`). On
the event table such markers are part of 13 empty text nodes, and on the team's page part of
Melact's 33,292 nodes against React's 31,890. Melact cannot drop them yet: an instance knows its
parent instance, not its place in its parent's view, and the node after it can change by renders
the instance does not see (a sibling's own state, a keyed move). Doing it needs `View` to give a
live part a way to its slot: the template frame and hole, or the list and index, it sits in, kept
on moves, from which the next node is found as React does, walking later slots until one has a
node. Laws to come with it: a dual law with empty components between keyed rows, conditional
siblings and components that start and stop rendering nothing, through random moves; the DOM
shows no empty text nodes; mutants: a slot not kept on a move, a search that stops at the first
sibling.

### Not yet: the parent's sources at build time

Parent and child are linked at run time: the parent's patch compares a child's inputs and passes
the bits that changed. Under `staged_pps` the compiler could go further, since it sees, at each
child element, the mask of the parent's sources each prop expression reads: a child hole whose props
read none of the sources that changed need not be compared at all, as `Instance.reaches` already
skips steps. Today the hole's own guard does that comparison with `===` on the values the hole reads,
which costs one comparison per value and needs no fact. The gain is the comparisons of the guards of
holes that cannot have changed; it needs the hole masks of `melhole/compiler/element.ml` to take the
graph's masks of the variables they read, a change to the shared compiler.

A callback ref that captures nothing that changes could likewise be made once instead of per render;
but React calls a new callback ref with `null` and then the element on every render, and a dual test
would see Melact skip those calls, so this waits for a reason-react form that says the ref is stable.

## Controlled inputs

`value` and `checked` are properties the user changes too. A guard compares a value with the one
written last, so when typing changes the DOM but not the state (an update that rejects or
filters the text, or a field cleared to the `""` it already held), nothing would write it back.
These two props become controlled holes, as in React: after an `input` or `change` event on the
element, and after the redraw the event causes, the hole puts its last written value back if the
DOM differs. The guard stays; the check after input costs one property read. One law, run against
reason-react with React 18 and against Melact, types and clicks into a controlled field and
checkbox whose handlers keep or reject the input, and compares what the page shows.

`onChange` follows the element, as React's change plugin does. On a `select` it listens to
`change` and fires on every one. On an `input` or a `textarea` it listens to both `input` and
`change` and fires only when what the element shows, its value or checked state, differs from what
was recorded, as React's value tracker does: the handler and every controlled write record it. So
typing fires once per character, the `change` a blur sends after it fires nothing, a checkbox click
(click, input, change) fires once, and a lone `change`, as Testing Library's `fireEvent.change`
sends, reaches the handler. The compiler picks the event from the tag; `ReactDOM.createElement`
does the same at run time. A dual law sends random typing, lone changes, blurs, checkbox clicks and
select changes to a page with all four and compares the calls and what the page shows with React's;
listening to `input` alone, or not checking the recorded value, each break it.

After the handlers of an `input` or `change` event on a controlled field Melact renders at once,
before it puts the field's value back, as React does with `flushSync` there: a key handler in the
same task, Enter after typing, sees the typed value. A dual law types a random word and presses
Enter in one task; rendering at the next microtask breaks it. And when a layout effect sets state,
the passive effects of that commit run before the render it causes, as React 18 flushes them before
sync work, so a `useEffect` sees the page of its own commit: a popover hidden until its layout
effect measured it is seen hidden; running them after the whole flush breaks a dual law.

## Two copies on one page

Two separately built apps on one page (a Meltea widget on a Melact site, two versions of the
package in one bundle) each carry their own melhole and each listen on `document`. Every copy
keeps its handlers on elements under its own property name (`$$melhole`, then `$$melhole2`, …,
counted on `globalThis`), so a click reaches the handlers of the copy that rendered the element,
once. A law mounts the same Meltea widget from two builds beside each other and nested, presses
and types at random, and checks every count; sharing one name doubles the first press.

## Bridges between Melact and Meltea

`melact.meltea` lets one build hold both front ends on one melhole, so that an app can move from
hooks to Meltea a screen at a time ([migration.md](migration.md)). It adds no code to melhole,
Meltea or Melact's runtime, and an app that does not link it carries none of it.

`MelteaProgram.sandbox` and `element` describe a program once: its parts, a `Component.t` of its
own and a typed hook key of its own. `<MelteaProgram program input onReport />` is an
`Instance.component` with that identity and the inputs `input` and `onReport`; its one hook slot
holds the running program: the model, the input it last took in, the model last drawn, the
subscriptions, and the `onReport` of the last render. A render applies `receive input` when the
input is a new value, and returns `Html.render (view model) send`, a child of the component like
any other, or `Instance.unchanged` when the model is the one last drawn, so a parent that renders
again with the same input costs no view call. A message updates the model at once, offers
`report message model` to the latest `onReport` inside the same event, runs the commands, and
invalidates the instance only when the model is a new value; Melact's scheduler draws it with
everything else in the flush. The subscriptions are applied and the commands of `init` and of
`receive` run after the commit, as layout effects. Unmounting stops the subscriptions and makes the
program drop every later message, so a command that settles afterwards sends nothing.

`MelactHtml.element (fun send -> <Widget … />)` is a hosted child that builds or patches the Melact
element in the program's draw and queues one `Instance.settle` for the end of it, so the widget's
layout effects run after the whole page is written, and its passive ones after the paint, as after
a Melact render. The widget re-renders on its own state through Melact's scheduler; when the program
draws it again, it is patched in place, keeping its state. Unmounting it runs its cleanups at once.

A law in `test/bridge` runs a Meltea program inside a Melact parent and the same screen written
with hooks under random clicks, typing, URL changes and unmounts, and compares the page and the
parent's callback trail after every step; another counts the program's view calls against the
inputs that change its model, and its URL listeners against whether it is mounted; a third runs a
Meltea app with a Melact widget against the same app with the widget in Meltea and counts the
widget's window listeners. Ten mutants of the bridges each break one.

## Events and makeProps

A handler prop compiles to `fun event -> handler (React.Event.ofNative event)`: `ofNative` is the
identity, and its result is polymorphic, so the handler's own type (`React.Event.Mouse.t`,
`Keyboard.t`, …) picks the family and the compiler needs no table of them. Every accessor reads the
native event; React's own members map onto the native ones (`isDefaultPrevented` is
`defaultPrevented`, `isPropagationStopped` is `cancelBubble`, `persist` does nothing). Delegation
sets `currentTarget` to the element whose handler runs, as React does, and removes it afterwards.

A `[@react.component]` has reason-react's shape: `make : props -> React.element`, so `Foo.make` is a
`props React.component` that wrappers, `React.memo` and `React.createElement` take as they do in
reason-react, and `makeProps` takes the labels, an optional `key` and `()`. Here `props` is
`< label : unit; size : unit option > React.props`, an unboxed element typed by the component's labels
(a labelled one is `unit`, an optional one `unit option`): `makeProps` builds the element itself (the
component's instance or pure view, with the key), and `make` is `%identity`. Components with the same
labels have the same type, in any module, as reason-react's props objects do, so a branch can pick one
of two (`if double then Tick.doubled else Tick.make`). JSX `<Foo label />` compiles to
`Foo.make (Foo.makeProps ~label ())`, which is one call with no props object at run time.

A component passed as a value is called by whoever takes it, and a JavaScript library calls it with a
props object of its own (recharts' `tick`, through a binding typed `'props -> React.element`). Under
`-typed`, every `Foo.make` (or a component of the same file) written where a value goes, other than
the first argument of `React.createElement`, `jsx` or `memo`, whose type is a compiled component's,
becomes `fun props -> React.called_with props (fun object -> Foo.make (Foo.makeProps ~label:object##label
?size:object##size ()))` with the labels `Foo.makeProps` takes, read from the type checker's environment:
a module that presets another's props (`let make = Base.make` and `let makeProps = Base.makeProps
~color:Current`, chained as deep as written) is rebuilt through its own `makeProps`, so its preset
holds. The type stays the same, so wrappers that take
`'props React.component` still get it, and `React.called_with` returns the props when they are
Melact's element (an object with `build` and `patch`), and builds the element from the object
otherwise. Without `-typed`, a component of another file passed to JavaScript gets an element where it
expects a props object. `React.createElement` (or `jsx`) of a component of the same file with an
argument other than its `makeProps` call, a props object as server-reason-react's `make_client` writes
it, becomes `make (makeProps ~label:object##label ())`. A module written by hand in reason-react's style,
with a `[@mel.obj] external makeProps` and `let make = props => …props##label…`, goes through the same
call and gets its props object, as under React. Since `props` has no fields, `React.memoCustomCompareProps` takes a
comparator over any type, as reason-react code writes it over the props object, and Melact does not
call it: a component renders again only when one of its props changes by `===`, and rendering is
pure, so a comparator could only skip a render that would show the same.

## Lazy components

A route split into its own chunk is written as a reason-react app writes it, with a binding to npm's
`lazy` (which melact-ppx turns into `React.lazy_`) over a dynamic import of the route's `make`:

```reason
[@mel.module "react"]
external lazy_: (unit => Js.Promise.t({. "default": React.component('props)})) => React.component('props) = "lazy";

let dashboard = lazy_(() => Js.import(Dashboard.make) |> Js.Promise.then_(make => Js.Promise.resolve({"default": make})));
/* <React.Suspense fallback> {React.createElement(dashboard, Dashboard.makeProps(~title, ()))} </React.Suspense> */
```

The lazy component is a boundary of the compiler, not a function it can see through: nothing is
spliced into or out of it, the route's hooks and memo cells live in the route's own instance, and
the parent's update graph sees one component call. At run time `React.lazy_` is one instance of its
own whose render waits on the import as `React.Experimental.usePromise` does: until the code arrives
the nearest Suspense boundary shows its fallback, then the route renders inside it, with the same
hook identity and updates as a component imported statically. The import starts at the first render
or at `React.preloadLazy dashboard` (on hover, say), runs once, and is kept; a failed import is
thrown to the nearest error boundary, as React keeps a rejected lazy. On the server a lazy
component throws, so its Suspense boundary is left to the client with the fallback written.

Melact's `make` is `%identity` and its JavaScript export does not exist, so under `-typed`
`Js.import(Dashboard.make)` becomes `Js.import(Dashboard.makeProps)` with the same adapter as a
component passed as a value: the chunk's `makeProps` builds the element from Melact's props or from
a props object (`React.createElement(dashboard, {})`). Melange leaves out the static import of a module
that the same file also imports dynamically, and a static call would pull the route back into the
main chunk anyway, so in such a file a call to `Dashboard.makeProps` (or any `Dashboard.xProps`) is
typed against it and then compiled as the props object reason-react would build
(`React.lazy_props`, through a `[@mel.obj]` external of the call's labels), as `Lazy_import`
arranges before melange.ppx. esbuild splits the chunk with `splitting: true` and `format: "esm"`.
Laws: `test/team` (`Routes`: a binding to npm's `lazy`, two routes, `makeProps`, a props object and a
JSX wrapper under one Suspense, click by click against reason-react on React 18) and
`test/team/lazy.test.mjs` (the fallback until the code arrives, one load across renders and
preloads, no fallback once preloaded). Mutants, each caught: the import not kept, its status not
tracked from the start, `Js.import` of `make` left as it is.

## Clones

React's `cloneElement` reads an element's description and adds props to it; a Melact element is compiled
code with its props in its template, so a clone has to be planned where the element is written. Under
`-typed` the compiler does that from both ends.

The component that clones is scanned on the typed tree of its `makeProps` (`Cloned`): a value comes from a
label when it is that parameter, a `let` or `match` binding of it, `React.Children.only` or `toArray` of it,
an element-typed parameter of a callback given to any function together with it (`Children.map`,
`mapWithIndex`, `Array.mapi`, a helper of the app's own), or an item of an array of them. Identifiers are the
type checker's, so shadowing and a list type of the app's own cannot mislead it, and names are resolved
through opens and aliases. A label whose value reaches `React.cloneElement`, or is passed to a label another
component clones, is recorded on `makeProps` as `[@melact.cloned ["children"]]`, which callers read from the
`.cmi`.

At a call the untyped pass nominates the labels the callee may clone (its fact, or this file's untyped
scan), and compiles each JSX literal given in them twice: as usual, and as `React.clonable (fun overrides ->
…)`, which a clone calls again with its props. A DOM literal becomes an element built from its props object
with the clone's over it (`React.overridden`), patched prop by prop; a component literal reads each label
through `match React.overriding overrides "label" with Some given -> given | None -> own`, whose branches keep the label's expected type for constructors and fields found by type (an optional
label reads through `overriding_optional`, undefined being `None`), and the typed pass adds every optional label of the callee's
`makeProps` the literal left out, so that a clone can set it. The typed pass then keeps the clonable form
only where the callee's fact, found through the file's environment, has the label, and makes a call with a
literal in a cloned label it did not nominate (the callee reached through an open or an alias) a compile
error. A `React.cloneElement` whose element it cannot trace to a label becomes `cloneElementUntraced`, which
carries the alert `unsupported`.

An element can also come from a JSX literal of the same function: bound by `let`, returned by a branch of a
`match` or `if` bound by `let` (the other branch may be a label), or written in the clone's argument. The
untyped pass nominates every literal that may reach a clone through such bindings and compiles it both ways;
the typed scan of the whole file, components or not, sees the clonable form as an origin and keeps it only for
a clone it traces. A clone is traced only when every element that can reach it comes from a label or a
literal: a `match` with one branch of unknown origin (an element taken out of an option, a call) leaves it
`cloneElementUntraced`. A caller is checked the same way: every element it gives to a label the callee's fact
records as cloned must come from a label of its own, a literal, a clone's result or `React.null` (which
`Children.map` and `toArray` skip), through `let`, `match` and `if`; any other (a call's result, an element taken
out of an option or a list) is wrapped in `React.unclonable`, whose alert `unclonable` reports it at build time
instead of a throw in the browser. A function that returns one of its arguments (`let renderIfTrue = (flag,
element) => flag ? element : React.null`) gets a fact of its own: the typed pass derives, for every function of a
structure, the arguments its result can come from and whether it can be `React.null`, and records them on the
binding as `[@melact.passes [1; null]]`, which reaches the `.cmi`. A call of such a function, from this file or
another, is followed into those arguments, so `<Wrapper> (renderIfTrue cond <Child />) </Wrapper>` compiles the
literal clonable and is not reported. A function that returns what a function it is given returns
(`let renderDefaultNull = (option, render) => switch (option) { | Some(value) => render(value) | None => React.null }`)
records it as `called 1`: a call is followed into the body of the function written in it, so
`renderDefaultNull(opt, value => <Child value />)` is traced, while a function given by name is not followed. An
element bound by `let` before it is given is derived as it would be given, `null` included; a clone refuses a
binding that can be `null`. A clone of the result in the cloning component stays untraced when the
function can return `null`, since a clone of `null` throws. A module with an interface has its `.cmi` from the
`.rei`, where the fact is written by hand on the `val`, and trusted. A clonable element also carries React's `props`, which libraries read before
cloning (`child.props.label`): a component literal calls its `makeProps` through `React.recording names`, an
identity of the function's type that keeps every label's expected type and records the arguments by label, and
a DOM literal hands its props object and children to `React.describing`; `clone_with` puts them on the element
with a clone's props over them, as React's `{...props, ...given}`. An element the scan of a component checks is not reported by the scan of the
whole file, which does not know the component's labels. At run time `cloneElement` builds the element again with the merged props
and keeps them for a clone of the clone. Laws: [`test/clones`](../test/clones), random renders with random clone plans (props objects over an element's
labels and DOM props, `undefined` and click handlers among them, clones of clones) through every way an element
reaches a clone, against reason-react on React 18, page and handlers after every render and click; in
`test/typed/laws`, random chains of `let`, `if`, `match` and `Children.only` over labels, literals and calls the
scan does not follow, cloned directly or in a callback of `List.fold_left`: a clone is traced exactly when every
leaf is a label or a literal, with those labels and literals recorded, and the untyped pass nominates every label
the typed scan finds; `test/team` `Hint`, `HintCard`, `Menu`, `Tabs` and `Framed` against
reason-react on React 18, click by click, and `Framed.Partial` compiled untraced; mutants that always keep the
plain form, add no missing labels, ignore the overrides, do not follow callbacks, nominate no literal, trace a
clone some of whose branches are unknown, merge in the wrong order, forget a clone's props in its clone, read
undefined as a value, do not follow a `let` in an expression or `Children.only`, or write `size="0"`, each fail
them. In `test/typed/laws`, a caller gives a cloning callee random chains of its own label, literals, unknown
calls, `React.null`, `let`, `if` and clones: it is reported exactly when a leaf is unknown; `test/team`
`Unclonable` has the team's shapes, with helpers of another module (`Render`) and of the same file, returning an
argument, one of two or a new element; the laws include helpers of the file that pick their argument or not. Mutants that report checked elements, do not skip `null`, do not follow a
clone's result or memoized JSX, or do not wrap, each fail them.

### What may reach a clone

The trace above answers one question exactly: is every element given here clonable? A clone it cannot trace used to
record nothing, so an element that went through a helper, a fold, a variant or an array filled by `push` before its
clone left the label out of the fact, its callers compiled plain literals, and the clone threw in the browser. For
what the exact trace leaves untraced, a second analysis over the typed tree (`Reach`) answers the other question,
where an element may come from, and over-approximates where that is safe: an extra label only costs callers a
clonable literal and a check.

Every value whose type can hold an element has nodes in a graph: what can be read from it and, when its type lets
anything be put into it (a function, an array, a mutable field, a type the analysis cannot see inside), what is put.
A binding, a `match`, a projection, a construction of a tuple, a list, a variant or a record, a branch and a closure
are edges; a mutable value's nodes are joined, so `Belt.Array.push acc child` then `acc[0]` is followed. The
elements that come out of a function are the elements it returns, not those it puts into its parameters: what it
writes into what it is given has nodes of its own, which reach the values a call hands it (the arguments of a local
call, and the argument a function of another module hands the callback where its fact or type moves elements from
the callback into that argument), and never its result. So a callback that gives a field of its record parameter to a
component, which may put anything into it, does not make what it returns unknown, while an array a local function or
a `Belt.Option.forEach` callback fills by `push` still holds what they push. A function given as an argument reaches
its parameter as what it returns and writes together, which a parameter cannot tell apart. The direction matters: rendering an element into a template gives the template elements of no known origin, which do not
flow back into the element. Origins are the component's labels, the function's parameters and what its caller puts
into its result, the file's JSX literals compiled clonable, clones' results, `React.null` and unknown elements: a
value of another module or of this one at the top level, JavaScript, an element a call builds.

A call is followed by what is known of the function. One of the file has a summary, iterated to a fixpoint over the
file: which parameters may reach a clone, which flow into the result or into another parameter (a function it calls,
an array it fills), which receive unknown elements. A function of another module has the same summary as a fact in
its `.cmi`, where its type alone says less: `[@melact.flows [(0, result); (2, clone); (unknown, result)]]`, a list of
`(source, target)` with sources a position, `items` of a position (`items 0`: the elements the argument contains, what
reading its elements' `props.children` yields where they are fragments, theirs and so on; an element stored in another
prop of an element, or a child of a host or component element, is not among them), `read` of a position (`read 0`:
the elements read out of the argument as `React.Children.toArray` reads them, every origin of the argument but a
`list`, see below), `result` (what a caller puts into the result later), `unknown`,
`null` or `list` (a new element made of what else flows there, as its items, which `React.Children` reads through and
which is never clonable itself), and targets a position, `result` or `clone`. A function with neither is read by its type, by parametricity:
an element in its result can only be one of its arguments' when every element-holding part of the result is a type
variable that occurs in an argument; a type variable the arguments do not have, `React.element` or a type it cannot
see into in the result (or in what it gives a function it is given) adds unknown elements there, and links every
argument to it. So `Belt.Array.keep`, `Array.reduce`, `List.rev`, `Option.map` or `fst` need no name, and `Obj.magic`
is unknown. An `external` that reads a field of the one `React.element` it is given is a projection of that element,
not a new one: before melange-ppx encodes an implementation's externals, melact-ppx keeps the path a `[@mel.get]`
reads under its `[@mel.scope]`s as `[@melact.get ["props"; "children"]]`, and the analysis reads `type`, `key`, `ref`
and `props` as holding no element, and `props.children` as the elements the argument contains, `(items 0, result)`:
not the argument, and not unknown. Any other getter, and one declared only in an interface, is read by its type.
What an element contains is what `React.Children` and a flatten read from it, the children of a fragment, and follows
where it comes from: a parameter's elements contain `items` of it; what a label's elements contain, and what a caller
later puts into the result, the callers answer for with the label or the result; a fragment literal compiled clonable
(its `make` returns what `React.Fragment.make` makes, keyed by `React.keyed` or not, through `let`, a sequence or a
lambda) contains the children its `make` builds; any other JSX literal compiled clonable, a host or a component
element, contains nothing: `cloneElement` clones the element it is given, not the elements stored in its props
or its children, which stay the same values, and only a fragment answers `props.children`; `null`
and a list contain nothing of their own; anything else, an element of another module or of JavaScript, contains
unknown elements. So a child-flattening helper, which keeps an element or, when its `type` is
`Fragment`, reads its `props.children` again, records `[(0, result); (items 0, result)]`: a caller that clones its
result must give elements that are clonable and contain clonable elements. In a fact, a literal the file compiles
clonable stands for what its `make` builds, the elements it contains included; a fragment the file does not compile
clonable (a literal whose `make` returns what `React.Fragment.make` makes, keyed by `React.keyed` or not) stands for
its children, which code that flattens it, or a clone through its key, reaches; any other literal of the file is
`unknown` to another file. So a keyed-fragment list helper, whose keyed fragments its module nominates (it clones
elsewhere) but does not clone, records `[(null, result); (list, result); (0, 2); (0, 3); (1, result); (3, result)]`:
the elements the callback makes, not `unknown`. A binding whose body is a value, `let same = React.array`, carries that
value's fact into its own `.cmi` (the fact the file derives for a function of the file, or the one written on a value
of another module, `[@melact.passes]` included), and a function of the file that calls it is summarized through it. A
`[@melact.passes]` fact is exact about the result and replaces what
the type or a summary says of it, without unknown; written on a binding or an `external` of an implementation file,
`let[@melact.passes [0]] f x = …` or `… [@@melact.passes [0]]`, the compiler moves it onto the name, where the `.cmi`
keeps it. Melact's own interfaces carry such facts: `React.Children.*`; `React.null` (`null`); `React.array`,
`React.list` and `Melhole.View.list` (`(0, result); (list, result)`); `React.of_child`, `React.to_child`,
`Melhole.View.with_key`, `React.keyed` and `React.Fragment` (what they are given, nothing new), so a fragment that only
gives an element a key passes the element on; `React.overriding` and `overriding_optional` (nothing: the props a clone
gives are its own, as for the clone's props themselves); and the cells `Melact_runtime.Memo` keeps memoized values in,
which move no element; `Memo.kept` at a site is taken for the value the same site's `Memo.store` puts there.
A list is a wrapper `React.Children` reads through, never an element a clone receives. `(0, result)` says the
result's elements are the argument, a list included; `(read 0, result)` says they are what is read out of it: every
origin of the argument but `list`. `React.Children.toArray` is the function that reads, and its fact says so:
`[@melact.flows [(read 0, result)]]`, in place of the `[@melact.passes [0]]` that made the list an element of its
result. A call of a function whose fact or summary has `(read N, …)` reads argument N out on the way, and the
summary of a function of the file records `(read K, result)` where the elements of its result were read out of its
argument K, through `toArray` or through a function whose own fact reads, and `(K, result)` only where some path
hands the argument on without reading it; where both happen it records both. So a child-flattening helper records
`(read 0, result)`, and so does a function of another file that calls it on its `children`, so such a function
given a list `React.array` makes hands a clone the items, not the list, across the `.cmi`. The
exact trace names `toArray` itself and follows elements through it as before; a function that returns `toArray x`
also gets `[@melact.passes [0]]` from the exact trace, and `passes`, which follows elements, not the list around
them, does not replace a `(read 0, result)` with `(0, result)`, in the file or in the `.cmi`. What callers prove
clonable of argument K (`(K, clone)`) holds of what is read out of it. The rule comes from the fact, never from the
type or the name: a function that returns its argument in an array (`[| x |]`) has `(0, result)` and passes the list
on, as `of_child`, `to_child`, `React.Children.only`, `React.keyed` and `React.Fragment` do, and a list cloned with
nothing reading it out stays unclonable.

The analysis decides only what the exact trace left untraced. A label that may reach a clone joins the component's
`[@melact.cloned]` fact when its callers can give it elements, as the exact trace decides: its type is `React.element`,
an array, a list or an option of them, or a type variable. A label of any other type never joins, whatever the
analysis of the functions it is given to lets reach a clone: a component that gives its `editor` label, of an
abstract type, to a function of each item in the callback of a keyed-fragment list helper would make a caller's
`React.unclonable` around that editor fail to typecheck. A
parameter that may reach one joins the function's `[@melact.flows]` fact; a literal that
may reach one stays clonable. A clone whose elements may come only from labels, parameters, literals and clones, and
at least one of the first three, is a plain `React.cloneElement`: callers carry the responsibility. One some element of
which may be unknown or `null` stays `cloneElementUntraced`, labels and literals recorded all the same. A caller that
gives a function of this file or another one, called or as a value, an element that may be unknown where it may reach
a clone is reported by `React.unclonableArgument`, whose alert is `unclonable`. A caller that gives a component's
cloned label an element the exact trace cannot see (the labels the may-analysis adds included: the exact scan of the
file is run again with them) is reported by `React.unclonable` unless the may-analysis finds that the element may come
only from labels, parameters, literals, clones, `null` and lists of them; a list or `null` is what `React.Children`
reads through or skips, and given to a component that clones the label itself, without `React.Children`, it fails
under React too. A memoized element is told by the value its cell stores, since every element a component's hooks
memoize shares the location of the cell. A value given to the label is checked element by element only when it is an
array written there or given to a function whose fact makes its result a list of the array's elements
(`(0, result); (list, result)`, as `React.array`): `wrap [| <em /> |]` is checked as a whole. A parameter or label counts as the callers'
responsibility only where they see the fact: when the file has an interface whose `val` lacks it, or the function is
in a functor's body, it is unknown. A module packed as a first-class value, `(module Page)`, is called through its
package type: where a function of it leaves elements it clones to its callers (a `clone` flow or `[@melact.cloned]`
labels) and the same value of the package type lacks that fact, the packing is reported, `React.unclonableModule ();
(module Page)`, whose alert is `unclonable`; a package type that carries the fact is not. A module given to a functor
or constrained by a signature (`(M : S)`, `module X : S = M`) is not checked yet. The untyped pass only nominates: in a file that clones or uses a function whose
fact clones, every literal written as a value (not what a component renders, not a child or a prop of a literal) and
every label of its components are compiled both ways, and the typed pass keeps the clonable form where a fact or the
analysis needs it; without `-typed` they all stay clonable. In any other file it nominates what its trace sees reach a
clone. That trace runs over the whole file before the rewrite, with the functions the file binds earlier as sources (a
function of a module of the file by the path it is called by, a later binding shadowing an earlier one), so a call of
one given to a label another file's component clones is followed into the literals the function returns, which the
rewrite of the caller would reach too late; and it follows a fragment into its items, which `React.Children` and code
that flattens it read through it. A function whose result reaches no clone keeps its literals plain, and a function
of another file is not followed: its fact says what it returns.

Laws: in `test/typed/laws`, random elements from labels, literals, unknown values and `null` through variants,
tuples, lists, `ref` cells and helpers of the file reach a clone or a function that clones: the clone is plain exactly
when no leaf is unknown or `null`, the call is reported otherwise, and every label and literal is recorded; a caller of
the file is reported for a label only the may-analysis finds cloned. `test/team` `Shape` (a menu's children, folded
into variants, cloned by another function, a label through a variant alone and a caller in another file), `Across` and
`Decorated` (helpers and a cloning function of other modules), `Pushed` (an accumulator filled by `push`) and
`Passed` (facts written by hand) against reason-react on React 18, with their compiled clones read; `Untraced` stays
untraced, labels recorded, and reports a call; `Hidden` is plain only where its `.rei` says so. Mutants that do not
follow constructions, do not read another module's fact, take every type as parametric, do not join a mutable value's
nodes, take unknown for clonable, ignore `[@melact.passes]`, drop the caller's report, ignore the interface, nominate
no more literals, do not scan callers again, do not see through memo cells, or forget a function's summary each fail
them.

Two run-time rules make what the analysis accepts in a cloned label clonable. `React.Children` reads a list whose
children all have keys as those children themselves (`View.list` used to rebuild a `with_key` wrapper for each, which
carried no clone), so a keyed literal stays clonable through `toArray` and `map`. And `React.cloneElement` of an element
that is not clonable itself but only keys another, as a keyed `React.Fragment` does under Melact (it renders its child),
clones what it keys and keys the result the same, as React keeps a clone's key.

Melact's elements are views, not React's `{ type, props }` objects, and only fragments answer those fields, since a
fragment is the element whose identity code tests to unwrap it: `React.Fragment.make` shows its children as a new
element whose `type` is `Symbol.for("react.fragment")`, the value of `[@mel.module "react"] external fragment =
"Fragment"` under React 18, React 19 and melact.compat, and whose `props.children` are the children. As React's, a
clone of a fragment is a fragment: the children's clone is not kept on it, and it has its own, which builds a fragment
again, with the clone's `children`, if it gives them, as its children and every other prop on the fragment, none
reaching the children. JSX writes `key=` on a component through `React.keyed`, which keeps a keyed fragment a fragment
and gives the keyed wrapper no clone of its own: a clone of it goes through the key to the fragment. No other element
has a `type`, and host and component elements carry nothing more. So code that unwraps fragments by their `type` before
cloning, as a menu does through a child-flattening helper, clones the elements inside, as under React, and code
that clones a fragment without unwrapping it puts the props on the fragment, where React loses them too. A fragment
compiled clonable because its file clones it is cloned through its literal, with the same result; `cloneElement` is
unchanged.

`test/team` covers these against reason-react on React 18: `Flattened` given a fragment, an element from
`Optional.renderDefaultNull`, `React.array` of keyed literals written in place and mapped, and `Optional.keyed`, a
helper of another module that fills an array with keyed fragments around what its callback makes; `Flattened.flatten`
has no fact written by hand and records `(items 0, result)` from its getters and `(read 0, result)` from
`toArray`; `Opened`, which clones each element `toArray`, `Flattened.flatten` and `Reading.items` (a function of
another file that returns `toArray` of its labelled argument, whose `.cmi` fact is `(read 0, result)`) read out of
`React.array` of literals: nothing is reported and every literal gets the props; `Unopened`, not mounted, whose clones
of such a list directly, through `React.Children.only` and through a function that returns it in an array all stay
`cloneElementUntraced`; `Unwrapped`, which clones what
`Flattened.flatten` of another file returns, given `Keyring.keyed`, keyed fragments of a module that clones them itself
and so compiles them clonable, around elements a callback makes: the inner elements get the clone's props, its clones
are plain and nothing is reported; `Unflattened`, which clones what `React.Children.toArray` gives without
flattening, given `Optional.keyed`: the props stay on the fragments and the inner elements do not get them;
`Listing.keyed`, a keyed-fragment list helper in a module that nominates every literal but clones none of its
fragments, flattened and cloned by `Flattened`, and `Same.same = React.array` with `Same.sameList` calling it, given to `Flattened`: their
facts carry the callback and the array, nothing is reported and the inner elements get the props; `Toggled`, whose
callback gives a label of an abstract type to a function of each item, compiles only because that label is not
cloned; `Linked`, whose callback gives a field of its record parameter to a
component label, and `Workspaces`, whose callback returns a fragment of a function of the
same file that does so and a divider, both through `Listing.keyed` into `Flattened`: nothing is reported and the inner
elements get the props, since what is put into the record is not among the callback's elements; `Filled`, an array a
local function and a `Belt.Option.forEach` callback fill by writing into their parameter, cloned: what they push is
compiled clonable; `Hinted`, in a file that neither clones
nor names a value whose fact clones, gives calls of functions of the file that return JSX to `Flattened`, directly
and inside a fragment: their literals are compiled clonable and get the props, and those of a function rendered as is
stay plain (`test/ppx/nominated.t` shows, without `-typed`, that they are not nominated at all); `Contents`, as a
caller gives a flattening function items whose props and children are unknown, gives a host
literal and a component literal that hold what `Contained.opaque` (JavaScript to the analysis) returns, and a
`React.Fragment` of its label, to `Contained.titled`, which flattens and clones: nothing is reported, the outer
elements and the fragment's child get the title; `Unclonable` a fragment
the hooks memoize and `Render.boxed [| … |]`, reported; `Untraced.Listed`, a clone a list may reach, untraced; `Packed`
the packing of `Paged` under a package type without its fact, reported once. Mutants that drop the acceptance, take a
list for unclonable in a label or clonable in a clone, drop the facts on `React.null`, `of_child`, `View.list`,
`React.array`, `with_key`, `Fragment.make` or `Fragment.makeProps`, locate a memoized element by its cell, split any
call's array, ignore the package type's facts or report no packing, or clone no key through, each fail them; so do a
fragment without its `type` (the inner elements lose the props), a getter of `props.children` read by its type
(`Flattened` and `Unwrapped` untraced), a fragment that keeps its children's clone (`Unflattened`'s inner elements get
the props), a fragment the file does not compile clonable exported as `unknown` (`Main` and `Toggled` report
`Listing.keyed`), a value bound to a value without its fact or read by its type in its file (`Main` reports `Same.same`
or `Same.sameList`), a label of any type joining `[@melact.cloned]` (`Main` does not typecheck), what a function puts
into its parameters counted among the elements it returns (`Linked` and `Workspaces` report), and what it writes lost
in a lambda, at a local call or where another module's function hands the callback an argument (`Filled` compiles
`filled-b` or `filled-c` plain and throws), no literal nominated inside a function of the file or no fragment followed
into its items (`Hinted` reports), every literal's body taken for what it contains (`Contents` reports its host and
component literals), no literal's body taken for it (`Contents`' fragment child, `Hinted` and others throw), and every literal of the file nominated (`nominated.t` shows the
function rendered as is clonable; under `-typed` the typed pass makes it plain, so no compiled output can tell).

## Refs

`ReactDOM.domRef` is abstract and holds what React holds: a ref object, whose `current` the element is written to,
or a function called with it. `Ref.domRef` and `Ref.callbackDomRef` are identities, and the runtime tells the two
apart as React does, by `typeof`, so a ref given to a JavaScript library bound with `[@mel.module]` (react-dnd's
connectors, floating-ui's `useMergeRefs`) or taken back from one is what it would be under React
([`test/team`](../test/team) `Refs`, against reason-react).

## DOM elements built at run time

Some reason-react code picks a tag at run time: `React.createElement (ReactDOM.stringToComponent
tag) (ReactDOM.domProps ~className ())`, `ReactDOM.createElement tag ~props children`,
`createDOMElementVariadic`, `ReactDOM.jsx`, `React.createElementVariadic`. No template can be made
for a tag the compiler does not know, so these elements are built by the runtime. `ReactDOM.domProps`
takes every DOM prop as an optional label with reason-react's types, generated at build time from the
same table `melact-ppx` uses (`Dom_props`), with an event's family (`Mouse`, `Form`, `UI`, …) taken
from its DOM event; it returns the props object, and `stringToComponent tag` is a
`domProps React.component` that `React.createElement` applies to it. The generated table also
says how each prop reaches the element: an attribute (text, flag, `"true"`/`"false"`, number), a
property, a controlled value, a delegated event, a style, a ref or inner HTML. A patch with the same
tag keeps the element, writes only the props whose values changed (`===`), removes those that went
and updates the children; another tag builds a new element. An app that does not use these functions
does not carry the table. A prop the table does not have is one React does not know either
(`data-state`, `aria-expanded` as a key, a custom attribute from floating-ui's `getReferenceProps`), and it is
written as React 18 writes one, on the client and on the server: as an attribute of its own name with the
value as text, a boolean only for `data-*` and `aria-*` (as `"true"`/`"false"`), and nothing for `null`,
`undefined`, a function, a symbol, a name starting with `on` or an invalid name; a later render without it
removes it ([`test/team`](../test/team) `Spread`, against reason-react). A known prop given as `null` or
`undefined` is not given, and one that held a value before is removed; `cols`, `rows`, `size` and `span`
are written only from 1 up, as React writes them and as compiled templates already did. A dual law builds elements all five ways from random tags, classes,
titles, flags, styles, handlers and children, and checks the page and the element's identity against
a model after every render and click, under React 18 and Melact.

React keeps an empty `style=""` once an element has had a style; Melact now does the same, for
compiled elements too, where it used to remove the attribute.

## Transitions

`Melhole.Transition.make` and `group` are a hosted child, like Melact's components, so the core
knows nothing about them and a bundle without them carries none of their code. The wrapper stays
mounted while its content changes. Around each patch of the content it takes the content's
top-level nodes before and after: a node that was there and is gone is an element that leaves, so
it is put back before the node that followed it (walking back through nodes that left too) and
runs the leave classes; a node that is new runs the enter classes. In a group it also reads every
kept element's rectangle before and after, and an element that moved gets a transform back to
its old place, cleared on the next frame with `name-move` on, as FLIP does. Each phase stops the
one before it on the same element, so an element removed while it enters only leaves. Classes are
switched after two animation frames, and the phase ends after `duration`, or when every animation
`getAnimations()` returns has finished, or, without the Web Animations API, after the longest delay
plus duration of its computed transition or animation. An element that leaves is `inert`. When the wrapper itself goes, the
elements still leaving go with it. meltea-ppx looks through `Html.transition_group` for
`Html.list (List.map …)`, so the list inside is still the keyed loop with selectors.

## Components from npm: melact.compat

`melact.compat` is npm's `react`, `react-dom`, `react-dom/client` and `react/jsx-runtime` written on
Melact's runtime. An app that wants a component library from npm aliases those four imports to it
in its bundler, as preact/compat is aliased, and the library's own code then runs on Melact: no React
is shipped. It is a spike; its laws cover react-select 5, @radix-ui/react-popover 1 and
react-window 2.

The shim interprets React elements at run time, which compiled Melact code never does, so it is
used only inside library components. Compiled code does not link it: an app without npm components
carries no byte of it.

- **Elements** are plain objects with React 18's `$$typeof` symbols, so `react-is` and
  `isValidElement` recognise them. `createElement`, `jsx`, `cloneElement`, `Children` and default
  props follow React 18's code, keys included.
- **Components** are Melact instances. A function component, `forwardRef`, `memo` and a context
  consumer each get one, and their hooks are Melact's hook slots read in call order. A class
  component keeps its object in a slot. It gets `getDerivedStateFromProps`, `shouldComponentUpdate`
  and `PureComponent`, and `getSnapshotBeforeUpdate` before the instance writes.
  `componentDidMount`, `componentDidUpdate` and `setState` callbacks run at layout-effect time, and
  `componentWillUnmount` runs when the instance is released. A React context is a Melact context, so
  it flows through Melact components between library components.
- **DOM elements** follow react-dom's prop rules: `class` and `for`, boolean and booleanish
  attributes, `aria-` and `data-` values, hyphenated SVG names, `px` on numbers in styles that take
  units, custom properties, `autoFocus`, and `value` and `checked` controlled as Melact's own inputs
  are.
- **Events.** A bubbling handler is put in melhole's delegated walk as a synthetic event:
  `nativeEvent`, `currentTarget` for each handler, `isPropagationStopped`, `isDefaultPrevented` and
  `persist`. A library's handlers and compiled Melact handlers therefore run in one walk, in tree
  order. Capture props walk from the document down to the target, `onMouseEnter` and `onMouseLeave`
  are made from over and out events, and events that reach only their target (scroll, load, media)
  listen on the element. A portal leaves an empty text node at its place. Events from inside the
  portal go on from that place, and effects are ordered by it.

In mlx, `[@react.component] external make : … = "default" [@@mel.module "react-select"]` no longer
fails to compile. melact-ppx writes reason-react's `makeProps`, and a `make` that mounts the
library's component through `Melact_compat.Bridge`. JSX written among such a component's
children, DOM tags and other components bound in the same file, compiles to React elements, so
`asChild`, `cloneElement` and `Children` see elements. Anything else stays compiled Melact content
and is rendered as it is, with Melact's context, scheduler and effect order. A server build of such
a file does not compile: these components render on the client only.

The laws found two bugs in Melact's ordering of effects. The fixes apply to every Melact app:

- Siblings mounted by one patch, such as the rows of a list whose keys all changed, ran their
  effects in reverse tree order, because a patch builds new siblings from the last one. Each such
  mount now keeps what it queued as a segment of the run of siblings it belongs to. When the run
  ends, the queues are rebuilt once with the segments in reverse order: when a mount does not
  continue it, or before the effects are sorted or run. N rows cost O(N), with no DOM reads. A first
  version spliced the queues at every mount, which was quadratic and doubled TodoMVC's filter steps
  in the browser. The ratchet now counts the queue cells this ordering copies ("queued jobs
  moved"), and a fixed program mounts 200 rows with effects between kept ones. That program records
  1,600 cells in the baseline; the old splice moves 160,792 and fails Law B. A dual law edits a keyed list of components
  with layout and passive effects at random, and after every edit the effects of the new rows must
  run as under React 18: layout effects first, each kind in list order. Before the fix it failed
  on its eighth run.
- Effects across a portal were sorted by document position instead of by the tree. The sort now
  runs a descendant's effects before its ancestor's. Inside a portal it orders by the portal's
  place, an empty text node, and then by position within the portal. This order is installed by
  melact.compat, through `Instance.tree_order`, so apps without its portals do not carry it.

Laws ([`test/compat`](../test/compat)). They are fast-check runs in jsdom: the same app on npm's
React 18 and on the shim, or `mixed.mlx` built with reason-react and with Melact, must show the same
DOM, focus and callback log after every step:

- react-select: a scripted session and random ones (typing, keys, menu, options, a portal menu, a
  value controlled from outside);
- Radix Popover: open and close by trigger, Escape and outside pointer, controlled and modal modes,
  `asChild`, a field in the content;
- react-window: scrolling, rows with state, changing row count and height, `scrollToRow`;
- mixed: random trees of OCaml components and library components (a box with bubble and capture
  handlers, a context provider and consumer, a portal, a class component) under random clicks,
  `stopPropagation` and re-renders (DOM, handler order, context, layout and passive effect order);
  react-select controlled from OCaml, a Popover whose trigger is a DOM tag written in mlx, and
  react-window rendering OCaml rows with state.

Each law has a mutant that fails it:

- numbers in styles without `px`;
- a controlled field put back from stale props;
- portals that do not pass events on;
- a provider that provides nothing;
- Melact content mounted again on every render;
- class lifecycles at passive time;
- capture handlers dropped;
- `useLayoutEffect` at passive time;
- each of the two ordering fixes reverted.

Known differences. Ids from `useId` are Melact's (`:m1:`), not React's (`:r0:`). `findDOMNode`,
`React.lazy` called by an npm library (Melact code has its own, see "Lazy components"), error boundaries written as classes (`componentDidCatch`) and Suspense inside library
code are not supported. `StrictMode` and `Profiler` render their children. `onChange` on an element
that is not a field is approximate. A Melact component given a style object with numbers (react-window's row
`style`) does not add `px`, since compiled style holes take strings: put the style on a DOM tag
written among the library component's children. Melact does not render again a child whose inputs
are unchanged, so effects without dependencies, and functions passed as components, behave as with
React Compiler rather than as with React.

On this spike's measurements (esbuild, minified, gzip -9), a counter on the shim is 23.4 kB, against
45.6 kB on React 18 and react-dom. react-select is 54.6 kB against 75.8 kB, Radix Popover 49.9
against 69.9, react-window 30.7 against 52.1. The sibling ordering fix and the hook for the portal order add
1.1 kB (0.4 kB gzip) to every Melact app; Meltea is unchanged.


## Components from npm: islands of npm's React

`melact.island` renders a component of a JavaScript React library with npm's React 18 itself. A
build picks it with `-foreign-engine island` (`(pps melange.ppx melact-ppx -- -foreign-engine
island)` and `(libraries melact melact.island)`); melact-ppx then emits the same `makeProps` and
`make` for a `[@react.component] external` as for melact.compat, through `Melact_island.Bridge`. The
app ships `react` and `react-dom` (45.6 kB gzip for React 18 with `react-dom/client`); an app
without such an external links none of it. Nothing parses the library's JavaScript: the binding is
the boundary.

- **An island** is a Melact host child: an element `melact-island` (`display: contents`) in
  Melact's DOM, and a portal of one shared React root into it. The island's component renders from
  a store of its own through `useSyncExternalStore`.
- **Props** cross field by field. A field equal (`Object.is`) to what the island last showed keeps
  its value, so a props object with every field equal is not given to React at all, and the island
  does not render: as React Compiler keeps a child whose props are equal, Melact's own components
  included. Melact content in a field becomes a slot: a `melact-slot` custom element
  (`display: contents`) that React renders and that takes the content in when React connects it, in
  React's mutation phase, so that the library's layout effects see it. Melact patches a slot's
  content itself, so changing only that content does not wake React. A slot's content is built when
  React first renders the slot and released when React unmounts it, as React mounts only what a
  library renders: a closed popover's content is not mounted. A function in the props is wrapped
  once; its Melact results become slots (react-window's `rowComponent`). A mount of another bound
  component, from any file, becomes a React element of the island's own tree, so libraries that
  read their children's DOM (react-window measures its rows) see the elements they rendered. So does
  each such mount in a list of Melact children (`<Recharts.LineChart><Recharts.XAxis /><Recharts.Line
  /></Recharts.LineChart>` with the components bound in another file): the list becomes an array of
  React elements, its other items a slot each, and the elements are marked as React marks children
  passed one by one, so React does not ask them for keys.
- **Commit.** Islands change during Melact's writes and commit after them, all at once, in one
  `flushSync` before Melact's layout effects (`Instance.before_layout`): a Melact parent's layout
  effect sees its islands' DOM. Melact components mounted in slots while React renders keep their
  effects apart (`Instance.captured`), which then join Melact's queues where the tree puts them
  (`Instance.queue_captured`, ordered by `Instance.tree_order`, which islands install to order
  through slots by the island's place). Two slots of one island go in the order of React's tree,
  read from their fibers, since a library may portal one of them elsewhere in the document.
- **Events.** Every slot carries React handlers that run Melact's delegated walk from where the
  last segment stopped up to the slot (`Events.segment`), so that Melact's handlers between islands
  run inside React's propagation, and a Melact `stopPropagation` becomes React's. As React's
  propagation leaves an island, the walk resumes at the island's host (`Events.resume_at`): content
  a library portals elsewhere bubbles to its Melact parents, as under React.
- **SVG.** A slot whose Melact content is SVG (a recharts `tick` that renders `<text>`) is a `g`,
  since an SVG parent renders no unknown element and a `melact-slot` there is no custom element; it
  takes its content in when React attaches its ref, which React does before the layout effects of the
  library's components above it.
- **Context** crosses islands: an island nested in another's slot is a portal rendered under that
  slot, so React context and synthetic bubbling follow the tree. An island built while React renders
  a slot goes among that slot's islands at once.

The laws run `mixed.mlx` a third time, built with islands (`test/compat/island`), against reason-react
on React 18: the same DOM, focus and callback log after every step, for random trees of OCaml and
JavaScript layers (clicks across layers with capture and `stopPropagation`, context, effects) and
for react-select, a Radix popover with `asChild` and react-window with OCaml rows. Two relaxations
are documented. Each engine's effects keep React's order among themselves, but how Melact's effects
and the islands' interleave differs, since the islands commit as one React commit, whose passive
effects React 18 runs at its end. And content that libraries portal into one container is compared
as a set of top-level nodes: an island's Melact content is one slot node there, so the content of a
portal from an island nested in that slot goes before or after the whole slot, where React
interleaves it with the slot's items. The slot goes first when anything precedes the nested island in
it, as a dialog's content precedes a select's menu inside it; the nested content goes first
otherwise. `test/compat/charts.test.mjs` runs a recharts 3 dashboard written as a team writes one: the chart
components bound in one file, series built in a `match` and passed as `React.array`, data, series and
chart kind in OCaml state, and legend labels that an OCaml `formatter` renders; after every random
click it draws the same SVG as reason-react on React 18. In a bound component's children,
melact-ppx follows `match` and `if` into their branches, turns `React.array` and `React.list` into
lists of children and `React.null` into `null`, so bound components written there stay React
elements; a bound component mounted elsewhere and passed in, keyed or not, becomes a React element
of the island's tree too, with its key. `test/compat/dnd.test.mjs` runs react-dnd 16 on melact.compat as the team uses it through its
bindings: `useDrag` and `useDrop` called from OCaml components inside a `DndProvider`, cards moved
between bins, with react-dnd's test backend, each step of a drag a frame or more after the last as
the events of a real drag are. It found a bug in Melact's effects: a component that rendered twice
before the commit's effects ran, by its own state and then by its parent's new props, queued its
effect twice, so it ran twice after one cleanup and the second subscription leaked; react-dnd then
failed on the next drag. An effect now remembers that it is in the commit's queues and runs once,
the version of its latest render, as under React. Without the fix the law fails.
`test/compat/economy.test.mjs` checks that a page of twenty islands renders
in React exactly the islands whose props changed, and nothing when only slot content changed. Each of
these mutants breaks a law: no Melact segment in slots, no resume at the island's host, every island
at the root, no tree order, captured effects dropped, a new props object on every patch.

**One app, two engines.** Hooks of a JavaScript library (react-dnd's `useDrag`, react-hook-form's
`useForm`) need the component that renders, which is a Melact instance, so they run on melact.compat;
a provider must share their context, so it runs there too. Under `-foreign-engine island`, melact-ppx
therefore picks the engine per package: the components of a package from which the same file binds a
`use…` external stay on melact.compat, and the others go to islands, their imports written as
`melact-island:<package>`; melact.island imports npm's React the same way. A component external without
`[@mel.module]` names JavaScript of the app's own module (a `%mel.raw` class, a function with hooks), whose
`react` is that module's, melact.compat once coloured, so it stays on melact.compat
([`test/compat/bundle`](../test/compat/bundle): a class and a function with `useState` from `%mel.raw`, which
crashed on an island with melact.compat's hook outside its render). A bound component of one
engine written among the children of one of the other is Melact content there. When the hooks of a
package are bound in another file than its components, `[@melact.engine compat]` (or `island`) on a
component external decides for it; a hook marked `island` is a compile error, since a hook runs in the
component that calls it. melact.island ships an
esbuild plugin (`plugin.mjs`, `esbuildColours`) that colours the module graph by importer: what a
`melact-island:` import reaches resolves as npm resolves it, `react` included, and keeps that colour;
everything else gets melact.compat's `react`, `react-dom` and `react/jsx-runtime`. The colours differ
only in those imports, so a module that reaches none of them, directly or through its own imports, is
the same in both and is bundled once, as npm bundles it; the plugin learns which modules reach React
from one more bundling, without writing, before each build (about as long again as the build). A
module that reaches React and is reached in both colours is bundled twice and listed by `duplicates()`. `test/compat/bundle.test.mjs` bundles
one app with esbuild both ways, with a recharts chart on an island and react-dnd's hooks and
`DndProvider` on melact.compat, and runs the bundles side by side: the same board, chart and drops as
reason-react on React 18 after random drags, and no module in both colours; `palette.js`, which imports
no React, is read by the app and, through an index file, by a component on the island, which must
see the app's object. Its `DndProvider` is
bound in a file of its own, marked `[@melact.engine compat]`, and a drag layer reads `useDragLayer`.
`node test/compat/bundle/browser.mjs` runs the same two bundles in Chromium with react-dnd's HTML5
backend: Playwright drags the cards with the mouse on both pages, and the board, drag layer, chart and
log are compared midway through each drag, once the hover has settled, and after it; 16 random runs
agree. Snapshotted 50 ms into a drag, the two pages can stand at different frames of the hover. Three mutants each break
it: no melact.compat `react` in the app's colour, island imports resolved in the app's colour, a
provider put on an island apart from its hooks. Three more break the bundling law: every island import
kept in the island colour (two palettes), only modules importing React directly kept there (52
duplicates), none kept there (recharts on melact.compat).

`test/compat/tiptap.test.mjs` binds tiptap as the team's apps do: `EditorContent` in one file and
`useEditor` in the file that calls it, with no hook beside the component, so the editor view goes to an
island and `useEditor` runs on melact.compat. The editor object crosses the engines, and editing it
with commands after random clicks shows the same DOM as reason-react on React 18; `@tiptap/react` is
bundled in both colours, its one duplicate. That holds while an app uses only `useEditor` and
`EditorContent`: React node views, `BubbleMenu` and `FloatingMenu` render through the editor's content
component and need both on one engine, which `[@melact.engine compat]` on `EditorContent` gives. A mutant
whose islands render nothing breaks it.

Not yet: server rendering of islands; slots inside SVG (a custom element is HTML only, so
Melact content inside a chart's `<svg>` needs a `<g>` slot); a native `change` event inside a slot
(React has no synthetic event for it on a slot, so Melact's handlers there run from the document);
the relative order of enter and leave handlers between engines. Islands cost every Melact app the
two hooks above in its runtime, 44 to 71 and about 30 to 55 gzip bytes.

## Laws

Accepted only with these holding, by property-based tests:

- **Equivalence:** a guarded refresh renders the same DOM and runs the same effects as an
  unguarded one, for any component and any sequence of state and prop changes.
- **Guard soundness:** a hole is evaluated whenever one of its free variables changed.
- **Guard economy:** a hole whose free variables are all unchanged is not evaluated.
- **Volatility:** a hole that reads mutable state is evaluated on every render.
- **Graph soundness:** a step of a component's update graph runs whenever a source in its mask changed,
  and a render that knows nothing of what changed runs every step.
- **Release:** after any edits and a clear, nothing a compiled loop made is reachable once the
  garbage is collected: no item, row, frame, node or handler, and nothing it was given but the last
  outer values, which go with the unmount (`test/view/release_laws_test.ml`, with `WeakRef`s and
  forced collections). Keeping the cleared frames or rows breaks it. The loop laws also run with
  int keys, and a plan of int keys is the plan of the same keys written as strings.
- **Ratchet:** a change may keep or lower the work done, never raise it. `test/ratchet` patches
  jsdom's prototypes to count DOM writes by kind, created nodes and layouts (a layout read after a
  write is a forced one), steps of DOM walks (TreeWalker, `compareDocumentPosition`, `contains`),
  and the programs count renders, effects, hole evaluations, keys and row
  refreshes, all per step. Law A runs random component trees and the bench's event table under
  React 18 and under Melact: in no step may Melact do more of a compared kind; a kind where it does
  more today is a known gap with its reason, and its total excess may only shrink. Law B keeps the
  totals of fixed Melact, Meltea and melhole runs in `test/ratchet/baseline.json`, which
  `node test/ratchet/lower.mjs` rewrites only downwards. Splicing hookless components into child
  slots again, sending `View.rows` always through the general keyed path, dropping a loop's no-op
  for the same list, unguarding the first hole of every template, or ordering effects by walking
  the whole document each break a law. A counter new to the suite is recorded once with
  `--admit=<counter>`. At the end of every step it also counts how many more properties script
  set on the page's nodes than at the end of the last step (`node expandos`), so that row data or
  handlers moved onto elements show up.

  What else is counted. Timers (`setTimeout`, `setInterval`, `requestIdleCallback`), animation
  frames, tasks (`setImmediate`, `MessagePort.postMessage`), microtasks (`queueMicrotask`) and
  promise reactions (`then`). Event listeners added and removed, on any target. The mutation records
  a `MutationObserver` sees on the document: another law checks that every record comes from a write
  the counters saw, so a write path the counters miss shows up. After the unmount, and a full garbage
  collection, what the run left behind: nodes it made that are out of the document and still
  reachable, listeners it added on targets still alive, timers and frame requests still pending, and
  properties it added to `window` or `document`. Selector matching (`querySelector`, `matches`,
  `closest`) is the browser's work and does not count as walking.

  The whole corpus runs. `test/ratchet/classics/driver.mjs` mounts each app of `bench/classics` and
  each repro in jsdom, in its React 18 (production) and its Melact build, and drives it through its
  own `scenario.mjs`, as `bench/classics/run.mjs` does in Chromium. Time is virtual: every timeout,
  interval, frame and `setImmediate` waits in one queue that the driver runs in order, so a run counts
  the same each time; a frame boundary is a paint. jsdom gets cheap stand-ins: `ResizeObserver` and
  `IntersectionObserver` report once (never intersecting), `scrollIntoView` and `scrollTo` do
  nothing, layout values are fixed (an element is 1000 by 20, a scroll box 600 high) and scroll
  positions are kept. A step that needs real geometry is skipped, with its reason, in the part file
  that lists the app (feed's steps on posts its infinite scroll loads, virtuallist's pick of visible
  rows). The apps are split into parts that run in parallel; the slowest parts run only with
  `RATCHET_SLOW` set, as CI and `lower.mjs` set it.

  A small change on a big page costs the same as on a small one. `test/ratchet/bigpage` is a page
  of rows of twelve elements each, more than 20,000 elements at 2,000 rows, with a debounced search
  field, rows that read `offsetTop`, forty rows marked from a context and a popover. Every step after
  the mount must count exactly the same at 2,000 rows as at 200, under React and under Melact; the
  constant allowed is zero. A walk of the whole page fails it. `Big_page.keystroke build rows` gives
  the counters of one keystroke on a page of that many rows.

  Server output. `test/ratchet/served` renders `bench/ssr`'s page with Melact's server at 10, 100 and
  1,000 rows: its HTML may have no more bytes than React's `renderToString` (Law A) or than last time
  (Law B, as `bytes served`). The page is then hydrated by Melact and, from React's own HTML, by
  React; after the hydration Law A holds per step, and the hydration's own excess over React's is
  recorded and may only shrink.

  Bundle size. `node test/ratchet/sizes.mjs` bundles every production build of Melact and Meltea
  code (bench/melact, bench/meltea, the hydrating clients of bench/ssr, each app of bench/classics,
  the examples) with esbuild and compares their gzip -9 sizes with `test/ratchet/sizes.json`; the
  law test fails when one grows. `--lower` records what shrank. Growth is recorded only with
  `--allow-growth=<reason>`, which the user approves and which keeps the reason in the file; a new
  bundle needs `--admit=<bundle>`.

  Each of these laws has caught a mutant: ordering effects by walking from the document root to its
  end (the big page, and Law B on nodes walked), a timeout per render (Law B on timers), skipping
  effect cleanups at unmount (listeners and nodes kept), a list of every cloned template (nodes
  kept), 2.5 kB more in the runtime (the size ratchet), a second space before each attribute the
  server writes (bytes served), and the counters forgetting `setAttribute` (the mutation record
  check). Time is virtual in every ratchet test, the ones driven by `act` too, so a timer never fires
  because the machine was slow.
