/* A function that flattens what it is given, as a child-flattening helper does, and clones every element it gets.
   Its fact asks callers for clonable elements and for clonable children of the fragments among them. opaque is
   JavaScript to the analysis: what it returns is unknown. */
external opaque: React.element => React.element = "%identity";

let titled = children =>
  Flattened.flatten(children)
  ->Belt.Array.mapWithIndex((index, child) => React.cloneElement(child, {"title": "c" ++ string_of_int(index)}))
  ->React.array;
