/* Items pushed into an accumulator, children with Belt.Array.push in a loop and another label with Js.Array.push,
   then cloned from it. */
[@react.component]
let make = (~children, ~extra) => {
  let (on, setOn) = React.useState(() => false);
  let all = React.Children.toArray(children);
  let acc = [||];
  for (index in 0 to Array.length(all) - 1) {
    Belt.Array.push(acc, all[index]);
  };
  Js.Array.push(~value=extra, acc)->ignore;
  <div className="pushed">
    {acc
     ->Belt.Array.mapWithIndex((index, child) =>
         React.cloneElement(child, {"title": (on ? "on" : "off") ++ string_of_int(index)})
       )
     ->React.array}
    <button className="pushed-toggle" onClick={_ => setOn(on => !on)}> {React.string("toggle")} </button>
  </div>;
};
