// Repros the team reported, in Reason: a constructor found by the type annotation of a let in a component with
// hooks (under -typed), record fields found by the annotation of a let's pattern there, and a component whose
// .rei declares [@react.component] make while the .re rebinds make with React.memo, and top-level JSX inside a local
// open of a module that has top-level JSX of its own (TosUsat opens TosT), and a component calling a data hook that
// takes React.useMemo1 as a parameter and reads a bool named useLayoutEffect (UseRemoteData), whose fact makes the
// component pure, and types -typed must classify without unfolding them: 32 levels that each hold the one below
// twice (Shared), a polymorphic variant and a Js.t object that hold themselves (Looping), and one attribute that reads 30 props,
// whose guard must compile in linear time (Wide), and closures a data hook calls only in its effect that call a
// getter with () (RemoteRequest), components without props (Bare), a field read with ## named as a local (Tooltip), and components passed as values to a
// JavaScript function that calls them with a props object of its own, switched between components with the same labels (Axis), local functions annotated
// type a. in a component with hooks (LocalGadt), and server-reason-react's make_client, which gives a component a props
// object through React.createElement (ClientLinks),
// components that preset another's makeProps two levels deep (Preset), and a module of another file that includes React
// and binds npm's useEffect6 itself, whose hooks are keyed by their types in its .cmi, without -hook-modules (Shadow,
// called from Shadowed), and a module of the file named as that one, whose useState is its own (Shadowing), and routes split by a binding to npm's React.lazy over Js.import of each
// route's make, rendered by createElement with makeProps or a props object and by JSX, under one Suspense (Routes), and props React
// does not know on an element built at run time from a props object, given and taken away (Spread), and React.cloneElement of
// elements given as JSX: a tooltip merging handlers into a DOM element (Hint), through a component that forwards its children
// (HintCard), a menu injecting labels its items did not set through Children.mapWithIndex (Menu), and a label other than
// children through Children.only, Children.toArray and Array.mapi, given literals in both branches of a conditional (Tabs), and clones only
// the may-analysis follows: a menu component, children folded into variants and cloned by another function (Shape), the same with helpers of
// other modules (Across, Decorated), an accumulator filled by push (Pushed) and facts written by hand (Passed), and refs made in loops of
// constant length under react-rules-of-hooks-ppx's opt-out, with the hook alert an error (Repeated), and a component of another file
// whose label holds a recursive polymorphic variant of a third, written where a GADT match refines a type, so that each expansion of
// the variant copies it anew (Dimensioned, Sized, Calc), and a component of another file that clones an optional label,
// left out and given (Omitted), and a custom hook a component defines with type a., which calls useRef at its top level
// and the component's own polymorphic function once (LocalHook), and a component a file exports by naming another's make
// and makeProps (Reexported). Melact must build them and
// show what reason-react on React 18 shows, click after click.
import * as Reason from "../../_build/default/test/team/react/output/test/team/react/Main.mjs";
import * as Melact from "../../_build/default/test/team/melact/output/test/team/melact/Main.mjs";
import { readFileSync, readdirSync } from "node:fs";
import { tick, shown } from "../compat/harness.mjs";

const settle = async (root) => {
  for (let round = 0; round < 4 || (root.querySelector(".route-loading") && round < 2000); round++) await tick();
};

test("constructors found by annotations and memoized components declared in .rei render as under React 18", async () => {
  const traces = [];
  for (const build of [Reason, Melact]) {
    const root = document.body.appendChild(document.createElement("div"));
    const layer = document.body.appendChild(document.createElement("div"));
    build.mount(root);
    await settle(root);
    const trace = [shown({ root, layer }).root];
    for (const selector of [".tabs-next", ".tabs-next", '[title="tip"]', '[title="card"]', '[title="tip"]', ".menu-item", ".menu-item", '[title="framed off"]', '[title="framed off"]', '[title="framed"]', ".picker-next", ".picker-next", ".folded-next", ".spread-toggle", ".spread-toggle", ".spread-toggle", ".route-count", ".route-title", ".route-count", ".route-switch", ".route-settings", ".route-title", ".route-switch", ".route-count", ".notify", ".double", ".gadt", ".gadt-whole", ".client-badge", ".shadowed", ".shadowing", ".shadowing-before", "button", ".say", ".remote", "button", ".tone", ".pattern", ".say", ".tone", ".remote", ".shared", ".pattern", ".tone", ".remote", ".say", ".shared", '[title="thunk"]', ".shape-item", ".shape-item.focused", ".pushed-toggle", ".passed-toggle", ".repeated", ".repeated"]) {
      root.querySelectorAll(selector)[0].click();
      await settle(root);
      trace.push(shown({ root, layer }).root);
    }
    traces.push(trace);
    root.remove();
    layer.remove();
  }
  expect(traces[1]).toEqual(traces[0]);
  expect(traces[0][traces[0].length - 1]).toContain("hi!!!");
  expect(traces[0][0]).toContain('<div class="dimensioned"><span class="sized">"width3"</><span class="sized">"label0"</></>');
  expect(traces[0][0]).toContain(
    '<div class="omitted"><b class="omitted-alone"></></><div class="omitted"><i class="omitted-extra" title="extra"></><b class="omitted-with"></></>',
  );
  expect(traces[0][0]).toContain('<button class="local-hook">"2:k,k/1:0"</>');
  expect(traces[0][0]).toContain('<b class="reexported" title="reexported"></>');
  expect(traces[0][0]).toContain(
    '<div class="shape"><button class="shape-item focused">"first"</><span class="shape-note">"note"</><button class="shape-item">"second"</><span class="shape-picked">"none/2"</></>',
  );
  expect(traces[0][traces[0].length - 1]).toContain(
    '<div class="shape"><button class="shape-item focused">"first"</><span class="shape-note">"note"</><button class="shape-item">"second"</><span class="shape-picked">"second/2"</></>',
  );
  expect(traces[0][traces[0].length - 1]).toContain(
    '<div class="across"><b class="across-a" title="t0"></><i class="across-b"></><u class="across-c" title="t2"></></><div class="decorated"><button class="decorated-item" title="decorated">"decorated"</></>',
  );
  expect(traces[0][traces[0].length - 1]).toContain(
    '<div class="pushed"><b class="pushed-a" title="on0"></><i class="pushed-b" title="on1"></><em class="pushed-extra" title="on2"></>',
  );
  expect(traces[0][traces[0].length - 1]).toContain(
    '<div class="passed"><b class="passed-a" title="on0"></><i class="passed-b" title="on1"></><em class="passed-extra" title="on2"></>',
  );
  expect(traces[0][0]).toContain('<b class="shape-single" title="single"></>');
  expect(traces[0][0]).toContain('<i class="shape-other" title="single"></>');
  expect(traces[0][0]).toContain('<div class="flattened"><b class="flattened-a" title="t0"></><i class="flattened-b" title="t1"></></>');
  expect(traces[0][0]).toContain('<div class="flattened"><u class="flattened-c" title="t0"></></>');
  expect(traces[0][0]).toContain('<div class="flattened"><b class="flattened-d" title="t0"></><i class="flattened-e" title="t1"></></>');
  expect(traces[0][0]).toContain('<div class="flattened"><b class="flattened-f" title="t0"></><b class="flattened-g" title="t1"></></>');
  expect(traces[0][0]).toContain('<div class="flattened"><b class="flattened-h" title="t0"></><b class="flattened-j" title="t1"></></>');
  expect(traces[0][0]).toContain('<div class="keyring"><i class="keyring-x"></><i class="keyring-y"></></>');
  expect(traces[0][0]).toContain('<div class="unwrapped"><b class="unwrapped-k" title="u0"></><b class="unwrapped-m" title="u1"></></>');
  expect(traces[0][traces[0].length - 1]).toContain('<span class="hint"><button class="trigger open" title="thunk">"thunked"</><span class="hint-label">"thunk"</></>');
  expect(traces[0][0]).toContain('<button class="repeated">"0: 0,0,0 0,0"</>');
  expect(traces[0][traces[0].length - 1]).toContain('<button class="repeated">"2: 12,22,32 102,202"</>');
  expect(traces[0][0]).toContain('href="/legal/usat"');
  expect(traces[0][1]).toContain('<div class="tabs"><button class="tabs-next">"next"</><span class="tab">"tab0"</><span class="tab active">"tab1"</></>');
  expect(traces[0][3]).toContain('<span class="hint"><button class="trigger open" title="tip">"hint"</><span class="hint-label">"tip"</></>');
  expect(traces[0][4]).toContain('<div class="hint-card"><span class="hint"><button class="trigger open" title="card">"card"</><span class="hint-label">"card"</>');
  expect(traces[0][6]).toContain('<button class="menu-item">"first"</><button class="menu-item focused">"second"</><button class="menu-item">"third"</><span class="menu-picked">"first"</>');
  expect(traces[0][0]).toContain('<span class="gap">"1/2:3"</>');
  expect(traces[0][0]).toContain('<span class="gap">"0:4t"</>');
  expect(traces[0][0]).toContain('<span class="gap">"7/8:5w"</>');
  expect(traces[0][0]).toContain('<span class="gap">"0:6"</>');
  expect(traces[0][0]).toContain('<span class="gap">"0:7"</>');
  expect(traces[0][0]).toContain('<span class="gap">"0:8"</>');
  expect(traces[0][0]).toContain('<span class="gap">"7/8:9w"</>');
  expect(traces[0][0]).toContain(
    '<div class="framed"><iframe class="framed-frame" loading="lazy" title="frame"></><span class="tab">"local"</><i class="framed-off" title="off"></><u class="framed-direct" title="direct"></><span class="hint"><button class="trigger" title="framed">"framed"</></><button class="framed-plain" title="framed off">"plain"</></>',
  );
  expect(traces[0][9]).toContain(
    '<b class="framed-on" title="on"></><u class="framed-direct" title="direct on"></><span class="hint"><button class="trigger" title="framed">"framed"</></><button class="framed-plain" title="framed on">"plain"</></>',
  );
  expect(traces[0][9]).toContain('<div class="framed-wrap" title="framed on"><span class="framed-inner">"inner"</></>');
  expect(traces[0][10]).toContain('<span class="hint"><button class="trigger open" title="framed">"framed"</><span class="hint-label">"framed"</></>');
  expect(traces[0][0]).toContain(
    '<div class="picker"><span class="picker-item focused">"one"</><span class="picker-item">"three"</><button class="picker-next">"one/one"</></>',
  );
  expect(traces[0][11]).toContain('<span class="picker-item">"one"</><span class="picker-item focused">"three"</><button class="picker-next">"three/three"</>');
  expect(traces[0][12]).toContain('<span class="picker-item focused">"one"</><span class="picker-item">"three"</><button class="picker-next">"one/one"</>');
  expect(traces[0][13]).toContain('<ul class="folded"><li class="folded-row">"alpha"</><li class="folded-row focused">"beta"</>');
  expect(traces[0][0]).toContain('<b class="refs-seen">"set set called"</>');
  expect(traces[0][0]).toContain('<ul class="folded"><li class="folded-row focused">"alpha"</><li class="folded-row">"beta"</>');
  expect(traces[0][0]).toContain('<div class="picker-hosts"><b class="kept first" title="first"></><i class="kept last" title="last"></></>');
  expect([traces[0][13], traces[0][14]].map((trace) => trace.match(/<span[^>]*>"spread"/)[0])).toEqual([
    '<span aria-expanded="false" aria-label="L" count="3" custom="c" data-flag="true" data-n="0" data-state="closed" id="spread-a">"spread"',
    '<span aria-controls="menu" aria-expanded="true" custom="d" data-flag="false" data-state="open" id="spread-b" nothing="now">"spread"',
  ]);
  expect(traces[0][19]).toContain(
    '<section class="route-dashboard"><h2>"Board!"</><button class="route-count">"2"</></><section class="route-dashboard"><h2>"Board! raw?"</>',
  );
  expect(traces[0][24]).toContain('<h2>"Board!! jsx?"</><button class="route-count">"0"</>');
  expect(traces[0][0]).toContain('<div class="bare">"bare"</><span class="bare-inner"></>');
  expect(traces[0][0]).toContain('<span class="bare-inner"></>"4"');
  expect(traces[0][traces[0].length - 1]).toContain(
    '<div class="interpolated" id="$hi!!!!!" title="url(\\"#hi!!!!!\\")">"#hi!!!!!""[#hi!!!!! and hi!!!!!]"</><div class="rows"><span>"v1"</><span>"hi!!!!!"</><i>"hi!!!!!v1"</><i>"n2hi!!!!!"</></><button class="notify">"4"</>',
  );
  expect(traces[0][traces[0].length - 1]).toContain(`"data hi!!!!!"" shown"`);
  expect(traces[0][0]).toContain(
    '<svg class="axis"><text class="tick" x="3" y="4">"p"</><text class="tick" x="5" y="6">"q%"</><text class="tick" x="3" y="4">"p"</><text class="tick" x="5" y="6">"q%"</><text class="tick local" x="7">"p"</>',
  );
  expect(traces[0][traces[0].length - 1]).toContain(
    '<button class="gadt">"16"</><div class="clients"><a class="client-link" href="/rsc/a">"A"</><a class="client-link" href="/rsc/b">"/rsc/b"</><button class="client-badge">"41"</><h3 class="client-title">"CLIENTS"</></><section class="preset"><div class="current simple">"a"</><div class="current list-item">"b"</><span class="current list-item">"js"</><span class="current list-item">"js"</><span class="current list-item">"js"</><span class="current list-item">"jsx"</></><button class="shadowed">"23"</><span><button class="shadowing-before">"11"</><button class="shadowing">"102"</></><button class="gadt-whole">"13"</>',
  );
  expect(traces[0][traces[0].length - 1]).toContain(
    '<svg class="axis"><text class="tick doubled" x="6" y="8">"pp"</><text class="tick doubled" x="10" y="12">"qq%"</><text class="tick" x="3" y="4">"p"</><text class="tick local" x="11">"q%"</>',
  );
});

test("a clone is traced only when every element that can reach it was written as JSX: here or given as a label", () => {
  const compiled = readFileSync("_build/default/test/team/melact/output/test/team/melact/Framed.mjs", "utf8");
  expect(compiled.match(/React\.cloneElementUntraced\(/g)).toBeNull();
  expect(compiled.match(/React\.cloneElement\(/g)).toHaveLength(6);
});

test("an element given to a cloned label from where the compiler cannot see JSX is reported at build time", () => {
  const compiled = readFileSync("_build/default/test/team/melact/output/test/team/melact/Unclonable.mjs", "utf8");
  expect(compiled.match(/React\.unclonable\(/g)).toHaveLength(5);
  expect(compiled.match(/Option\.map\(React\.unclonable, maybe\)/g)).toHaveLength(1);
  const others = readdirSync("_build/default/test/team/melact/output/test/team/melact")
    .filter((name) => name.endsWith(".mjs") && name !== "Unclonable.mjs")
    .filter((name) => readFileSync(`_build/default/test/team/melact/output/test/team/melact/${name}`, "utf8").includes("React.unclonable("));
  expect(others).toEqual([]);
});

test("a closure a data hook calls only in its effect leaves the component pure, as one it calls while rendering does not", () => {
  const compiled = readFileSync("_build/default/test/team/melact/output/test/team/melact/RemoteRequest.mjs", "utf8");
  const kind = (name) => compiled.match(new RegExp(`Component\\.(pure|make)\\("RemoteRequest\\.${name}\\.make"`))?.[1];
  expect([kind("ViaUse1"), kind("ViaUse"), kind("CalledNow")]).toEqual(["pure", "pure", "make"]);
});

test("hooks named as plain functions get facts across files under -typed: Chained is pure, Modal reads the page through Previous.whenChanged's ref", () => {
  const kind = (file, name) =>
    readFileSync(`_build/default/test/team/melact/output/test/team/melact/${file}.mjs`, "utf8").match(
      new RegExp(`Component\\.(pure|make)\\("${name}"`),
    )?.[1];
  expect([kind("Modal", "Modal.make"), kind("Chained", "Chained.make")]).toEqual(["make", "pure"]);
});

const compiledTeam = (name) => readFileSync(`_build/default/test/team/melact/output/test/team/melact/${name}.mjs`, "utf8");
const counted = (text, pattern) => (text.match(pattern) ?? []).length;

test("a clone the exact trace leaves untraced is plain when every element that may reach it comes from labels, arguments or literals", () => {
  const names = ["Shape", "Decorate", "Pushed", "Passed"];
  expect(names.map((name) => counted(compiledTeam(name), /React\.cloneElementUntraced\(/g))).toEqual([0, 0, 0, 0]);
  expect(names.map((name) => counted(compiledTeam(name), /React\.cloneElement\(/g))).toEqual([2, 1, 1, 1]);
});

test("a clone some element may reach from where the compiler cannot look stays untraced, and its labels are recorded all the same", () => {
  const untraced = compiledTeam("Untraced");
  expect(counted(untraced, /React\.cloneElementUntraced\(/g)).toBe(3);
  expect(counted(untraced, /React\.clonable\(/g)).toBe(4);
  expect(counted(untraced, /React\.unclonableArgument\(/g)).toBe(1);
  const others = readdirSync("_build/default/test/team/melact/output/test/team/melact")
    .filter((name) => name.endsWith(".mjs") && name !== "Untraced.mjs")
    .filter((name) => readFileSync(`_build/default/test/team/melact/output/test/team/melact/${name}`, "utf8").includes("React.unclonableArgument("));
  expect(others).toEqual([]);
});

test("a module whose function leaves a cloned element to its callers is reported where it is packed under a type without that fact", () => {
  expect(counted(compiledTeam("Paged"), /React\.unclonable/g)).toBe(0);
  expect(counted(compiledTeam("Packed"), /React\.unclonableModule\(\)/g)).toBe(1);
});

test("a function that clones its parameter behind an interface is plain only where the interface says so", () => {
  const hidden = compiledTeam("Hidden");
  expect([counted(hidden, /React\.cloneElementUntraced\(/g), counted(hidden, /React\.cloneElement\(/g)]).toEqual([1, 1]);
});

test("a flatten by a fragment's type and props.children is derived across files, and keyed fragments compiled to be cloned are flattened, not cloned", () => {
  const names = ["Flattened", "Unwrapped", "Keyring"];
  expect(names.map((name) => counted(compiledTeam(name), /React\.cloneElementUntraced\(/g))).toEqual([0, 0, 0]);
  expect(names.map((name) => counted(compiledTeam(name), /React\.cloneElement\(/g))).toEqual([1, 1, 1]);
  expect(counted(compiledTeam("Keyring"), /React\.clonable\(/g)).toBe(1);
  expect(compiledTeam("Flattened")).not.toContain("melact.passes");
});

test("a clone of a keyed fragment is a fragment, and fragments, values bound to values and labels that hold no element keep their facts across files", async () => {
  const pages = [];
  for (const build of [Reason, Melact]) {
    const root = document.body.appendChild(document.createElement("div"));
    const layer = document.body.appendChild(document.createElement("div"));
    build.mount(root);
    await settle(root);
    pages.push(shown({ root, layer }).root);
    root.remove();
    layer.remove();
  }
  expect(pages[1]).toEqual(pages[0]);
  for (const page of pages) {
    expect(page).toContain('<div class="unflattened"><b class="unflattened-n"></><b class="unflattened-p"></></>');
    expect(page).toContain('<div class="flattened"><b class="listing-q" title="t0"></><b class="listing-r" title="t1"></></>');
    expect(page).toContain('<div class="flattened"><b class="same-s" title="t0"></><i class="same-v" title="t1"></></>');
    expect(page).toContain('<div class="flattened"><b class="same-w" title="t0"></></>');
    expect(page).toContain('<div class="flattened"><button class="toggled" title="t0">"toggled"</></>');
  }
  expect(["Main", "Listing", "Same", "Toggled"].map((name) => counted(compiledTeam(name), /React\.unclonable/g))).toEqual([0, 0, 0, 0]);
  expect(counted(compiledTeam("Listing"), /React\.clonable\(/g)).toBe(0);
});

test("what a callback puts into its parameter, or a function it calls puts there, is not among the elements it returns", async () => {
  const pages = [];
  for (const build of [Reason, Melact]) {
    const root = document.body.appendChild(document.createElement("div"));
    const layer = document.body.appendChild(document.createElement("div"));
    build.mount(root);
    await settle(root);
    pages.push(shown({ root, layer }).root);
    root.remove();
    layer.remove();
  }
  expect(pages[1]).toEqual(pages[0]);
  for (const page of pages) {
    expect(page).toContain(
      '<div class="flattened"><b class="linked-hint" title="t0"></><a class="linked" title="t1"><i class="linked-mark"></>"l1"</><a class="linked" title="t2"><i class="linked-mark"></>"l2"</></>',
    );
    expect(page).toContain(
      '<div class="flattened"><span class="workspace" title="t0"><i class="workspace-plan"></>"w1"</><hr class="workspace-divider" title="t1"></><span class="workspace" title="t2"><i class="workspace-plan"></>"w2"</><hr class="workspace-divider" title="t3"></></>',
    );
    expect(page).toContain('<div class="filled"><b class="filled-a" title="f0"></><i class="filled-b" title="f1"></><u class="filled-c" title="f2"></></>');
  }
  expect(["Main", "Linked", "Workspaces", "Toggled"].map((name) => counted(compiledTeam(name), /React\.unclonable/g))).toEqual([0, 0, 0, 0]);
  expect(counted(compiledTeam("Filled"), /React\.clonable\(/g)).toBe(3);
  expect(counted(compiledTeam("Filled"), /React\.cloneElementUntraced\(/g)).toBe(0);
});

test("the literals a function of the file returns are compiled clonable where a call of it reaches a clone, and only there", async () => {
  const pages = [];
  for (const build of [Reason, Melact]) {
    const root = document.body.appendChild(document.createElement("div"));
    const layer = document.body.appendChild(document.createElement("div"));
    build.mount(root);
    await settle(root);
    pages.push(shown({ root, layer }).root);
    root.remove();
    layer.remove();
  }
  expect(pages[1]).toEqual(pages[0]);
  for (const page of pages) {
    expect(page).toContain(
      '<div class="hinted"><div class="flattened"><b class="hinted-hint" title="t0">"h1"</></><div class="flattened"><em class="hinted-badge" title="t0">"h1"</><i class="hinted-item" title="t1"></></><u class="hinted-aside">"h1"</></>',
    );
  }
  const hinted = compiledTeam("Hinted");
  const body = (name) => hinted.slice(hinted.indexOf(`function ${name}(`), hinted.indexOf("\n}\n", hinted.indexOf(`function ${name}(`)));
  expect(counted(hinted, /React\.unclonable/g)).toBe(0);
  expect(["hint", "badge", "aside"].map((name) => counted(body(name), /React\.clonable\(/g))).toEqual([1, 1, 0]);
});

test("a literal's props and children are not the elements flattening it yields: only a fragment's children are", async () => {
  const pages = [];
  for (const build of [Reason, Melact]) {
    const root = document.body.appendChild(document.createElement("div"));
    const layer = document.body.appendChild(document.createElement("div"));
    build.mount(root);
    await settle(root);
    pages.push(shown({ root, layer }).root);
    root.remove();
    layer.remove();
  }
  expect(pages[1]).toEqual(pages[0]);
  for (const page of pages) {
    expect(page).toContain('<div class="contents"><b class="contents-host" title="c0"><em class="contents-addon"></></>');
    expect(page).toContain('<span class="contents-tag" title="c0"><em class="contents-addon"></><em class="contents-addon"></></>');
    expect(page).toContain('<em class="contents-addon" title="c0"></></>');
  }
  expect(["Contents", "Contained", "Main"].map((name) => counted(compiledTeam(name), /React\.unclonable/g))).toEqual([0, 0, 0]);
  expect(counted(compiledTeam("Contents"), /React\.clonable\(/g)).toBe(3);
});

test("React.Children.toArray reads through a list React.array makes: the clone gets its elements, never the list", async () => {
  const pages = [];
  for (const build of [Reason, Melact]) {
    const root = document.body.appendChild(document.createElement("div"));
    const layer = document.body.appendChild(document.createElement("div"));
    build.mount(root);
    await settle(root);
    pages.push(shown({ root, layer }).root);
    root.remove();
    layer.remove();
  }
  expect(pages[1]).toEqual(pages[0]);
  for (const page of pages) {
    expect(page).toContain(
      '<div class="opened"><b class="opened-a" title="o0"></><i class="opened-b" title="o1"></><u class="opened-c" title="o0"></><s class="opened-d" title="o0"></></>',
    );
  }
  expect(counted(compiledTeam("Opened"), /React\.unclonable/g)).toBe(0);
  expect(counted(compiledTeam("Opened"), /React\.clonable\(/g)).toBe(4);
  const unopened = compiledTeam("Unopened");
  expect([counted(unopened, /React\.cloneElementUntraced\(/g), counted(unopened, /React\.cloneElement\(/g)]).toEqual([3, 0]);
});
