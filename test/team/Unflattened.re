/* Unwrapped without the flatten: a clone of every child React.Children.toArray gives, here keyed fragments of another
   module that does not compile them clonable. A clone of a fragment is a fragment again: the prop stays on it and does
   not reach the element inside, under React as under Melact. */
[@react.component]
let make = (~children) =>
  <div className="unflattened">
    {React.Children.toArray(children)
     ->Belt.Array.mapWithIndex((index, child) => React.cloneElement(child, {"title": "n" ++ string_of_int(index)}))
     ->React.array}
  </div>;
