/* A menu over a child-flattening helper of another module: Flattened.flatten, whose fact the compiler derives from
   the getters of a fragment's type and children, and a clone of every element it flattens. Given Keyring.keyed, the
   clones reach the elements inside the fragments, under React and under Melact. */
[@react.component]
let make = (~children) =>
  <div className="unwrapped">
    {Flattened.flatten(children)
     ->Belt.Array.mapWithIndex((index, child) => React.cloneElement(child, {"title": "u" ++ string_of_int(index)}))
     ->React.array}
  </div>;
