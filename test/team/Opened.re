/* What a child-flattening helper reads out of a list a helper bound to React.array makes: literals put in a list by
   React.array, read out by React.Children.toArray directly or through Flattened.flatten and Reading.items, whose
   derived facts say they read their argument out, and given to a function that clones each element. React.Children reads through the list, so the clone gets the literals, never the list:
   nothing is reported and the title lands on each literal. */
let titled = items =>
  items
  ->Belt.Array.mapWithIndex((index, child) => React.cloneElement(child, {"title": "o" ++ string_of_int(index)}))
  ->React.array;

[@react.component]
let make = () =>
  <div className="opened">
    {titled(React.Children.toArray(React.array([|<b key="a" className="opened-a" />, <i key="b" className="opened-b" />|])))}
    {titled(Flattened.flatten(React.array([|<u key="c" className="opened-c" />|])))}
    {titled(Reading.items(~children=React.array([|<s key="d" className="opened-d" />|])))}
  </div>;
