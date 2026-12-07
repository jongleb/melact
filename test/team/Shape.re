/* A menu component: children through a helper of the file, folded with Belt.Array.reduce into a list of
   variants (an inline record for the focusable ones) returned in a tuple, then cloned by another top-level function
   given to Belt.List.map. Whether an item is focusable is read from its props, as libraries read child.props; the
   clone is not traced, the may-analysis records children and keeps the callers' literals clonable. Single takes its
   label through the variant alone, which a callback given to reduce would not tell apart. */
type childProps = {label: option(string)};

[@mel.get] external childProps: React.element => childProps = "props";

type entry =
  | Plain(React.element)
  | Focusable({
      child: React.element,
      index: int,
      focused: bool,
    });

module Item = {
  [@react.component]
  let make = (~label: string, ~isFocused=false, ~onPick=?) =>
    <button
      className={isFocused ? "shape-item focused" : "shape-item"}
      onClick={_ => Option.iter(pick => pick(label), onPick)}>
      {React.string(label)}
    </button>;
};

let flatten = children => React.Children.toArray(children);

let focusable = child => Option.is_some(childProps(child).label);

let entries = (~children, ~active) => {
  let (count, pairs) =
    children
    ->flatten
    ->Belt.Array.reduce((0, []), ((count, pairs), child) =>
        switch (focusable(child)) {
        | true => (count + 1, [Focusable({child, index: count, focused: active == count}), ...pairs])
        | false => (count, [Plain(child), ...pairs])
        }
      );
  (count, Belt.List.reverse(pairs));
};

let shown = (~onPick, entry) =>
  switch (entry) {
  | Plain(child) => child
  | Focusable({child, index, focused}) =>
    React.cloneElement(child, {"isFocused": focused, "onPick": label => onPick(index, label)})
  };

module Menu = {
  [@react.component]
  let make = (~children) => {
    let (active, setActive) = React.useState(() => 0);
    let (picked, setPicked) = React.useState(() => "none");
    let (count, pairs) = entries(~children, ~active);
    <div className="shape">
      {pairs
       ->Belt.List.map(
           shown(~onPick=(index, label) => {
             setPicked(_ => label);
             setActive(_ => (index + 1) mod count);
           }),
         )
       ->Belt.List.toArray
       ->React.array}
      <span className="shape-picked"> {React.string(picked ++ "/" ++ string_of_int(count))} </span>
    </div>;
  };
};

/* The label only in a variant, built and taken apart by functions of the file, with no callback in between. */
let boxed = child => Plain(child);

let unboxed = entry =>
  switch (entry) {
  | Plain(child) => child
  | Focusable({child, _}) => child
  };

module Single = {
  [@react.component]
  let make = (~children) => React.cloneElement(unboxed(boxed(children)), {"title": "single"});
};

[@react.component]
let make = () =>
  <div>
    <Menu>
      <Item label="first" />
      <span className="shape-note"> {React.string("note")} </span>
      <Item label="second" />
    </Menu>
    <Single> <b className="shape-single" /> </Single>
  </div>;
