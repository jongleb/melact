/* Facts written by hand in an implementation: [@melact.passes [0]] on a binding that reads a fragment's children
   through an external getter, as a child-flattening helper does, and on an external. The elements then go
   through a variant before the clone, which only the may-analysis follows; without the facts it would see elements
   from where it cannot look and leave the clone untraced. */
type wrapped =
  | Wrapped(React.element);

[@mel.get] [@mel.scope "props"] external childrenOf: React.element => React.element = "children";

let isFragment: React.element => bool = [%raw {|function (_) { return false }|}];

[@melact.passes [0]]
let rec flat = children =>
  React.Children.toArray(children)
  ->Belt.Array.reduce([||], (acc, child) =>
      Belt.Array.concat(acc, isFragment(child) ? flat(childrenOf(child)) : [|child|])
    );

[@melact.passes [0]] external same: React.element => React.element = "%identity";

[@react.component]
let make = (~children, ~extra) => {
  let (on, setOn) = React.useState(() => false);
  let items = Belt.Array.concat(flat(children), [|same(extra)|])->Belt.Array.map(child => Wrapped(child));
  <div className="passed">
    {items
     ->Belt.Array.mapWithIndex((index, Wrapped(child)) =>
         React.cloneElement(child, {"title": (on ? "on" : "off") ++ string_of_int(index)})
       )
     ->React.array}
    <button className="passed-toggle" onClick={_ => setOn(on => !on)}> {React.string("toggle")} </button>
  </div>;
};
