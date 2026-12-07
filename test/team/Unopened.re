/* A list React.array makes, cloned with nothing reading it out: directly, through React.Children.only, which
   returns the element it is given, and through wrapped, a function of the file of the same type as
   React.Children.toArray that returns its argument in an array without reading it. The list is a new element itself,
   so all three clones stay cloneElementUntraced, though its items are literals. Not mounted. */
[@alert "-unsupported"];

let wrapped = element => [|element|];

[@react.component]
let make = (~flag) =>
  <div>
    {React.cloneElement(React.array([|<em key="a" />|]), {"title": "listed"})}
    {React.cloneElement(React.Children.only(flag ? React.array([|<em key="b" />|]) : <em />), {"title": "only"})}
    {React.cloneElement(wrapped(React.array([|<em key="c" />|]))[0], {"title": "wrapped"})}
  </div>;
