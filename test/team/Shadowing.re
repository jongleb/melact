// Shadow means two modules here. Above the binding it is the file that includes React, whose useState takes its call
// site's key, found by its type in that file's .cmi. Below it is a module of this file, made by a functor so that its
// useState is not read as a custom hook of the file: it takes no key, whatever the other Shadow's type says.
module Before = {
  [@react.component]
  let make = () => {
    let (count, setCount) = Shadow.useState(() => 10);
    <button className="shadowing-before" onClick={_ => setCount(n => n + 1)}> {React.int(count)} </button>;
  };
};

module Counting = (Start: {let from: int;}) => {
  let useState = step => React.useState(() => Start.from + step);
};

module Shadow =
  Counting({
    let from = 100;
  });

[@react.component]
let make = () => {
  let (count, setCount) = Shadow.useState(1);
  <span>
    <Before />
    <button className="shadowing" onClick={_ => setCount(n => n + 1)}> {React.int(count)} </button>
  </span>;
};
