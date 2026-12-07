/* An option-rendering helper of another module, written as Belt.Option.mapWithDefault over null and
   a render function, whose result the exact trace cannot derive and the may-analysis reads by its type. */
let renderDefaultNull = (maybe, render) => Belt.Option.mapWithDefault(maybe, React.null, render);

/* A keyed-fragment list helper, in a module that clones nothing: an array filled with null, then with each element
   in a fragment that only gives it a key, which a clone goes through. */
let keyed = (items, toKey, toEl) => {
  let acc = Belt.Array.make(Belt.Array.length(items), React.null);
  Belt.Array.forEachWithIndex(items, (index, item) =>
    Belt.Array.setUnsafe(acc, index, <React.Fragment key={toKey(item)}> {toEl(item)} </React.Fragment>)
  );
  React.array(acc);
};
