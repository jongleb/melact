[@react.component]
let make = (~extra: option(React.element)=?, ~children: React.element) =>
  <div className="omitted">
    {switch (extra) {
     | Some(element) => React.cloneElement(element, {"title": "extra"})
     | None => React.null
     }}
    children
  </div>;
