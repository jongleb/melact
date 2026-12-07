/* A helper module: a component that clones what it is given, so that melact-ppx nominates every literal of the file,
   and a keyed-fragment list helper, which fills an array with each element a callback makes in a fragment
   that only gives it a key, and clones none of them. Its fragments are not compiled clonable; its fact says that the
   callback's elements are the result, as the children of those fragments, and nothing unknown. */
module Forwarded = {
  [@react.component]
  let make = (~children, ~props) => React.cloneElement(children, props);
};

let keyed = (items, toKey, toEl) => {
  let acc = Belt.Array.make(Belt.Array.length(items), React.null);
  Belt.Array.forEachWithIndex(items, (index, item) =>
    Belt.Array.setUnsafe(acc, index, <React.Fragment key={toKey(item)}> {toEl(item)} </React.Fragment>)
  );
  React.array(acc);
};
