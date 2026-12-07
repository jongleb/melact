module Inner = {
  [@react.component]
  let make = (~children: React.element) => React.cloneElement(children, {"title": "reexported"});
};

let make = Inner.make;
let makeProps = Inner.makeProps;
