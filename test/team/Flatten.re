/* A helper of another module for Across: children flattened with Children.toArray and a fold. */
let items = children =>
  React.Children.toArray(children)->Belt.Array.reduce([||], (acc, child) => Belt.Array.concat(acc, [|child|]));
