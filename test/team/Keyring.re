/* A keyed-fragment array helper in a module that also clones: each element a callback makes, in a fragment that only
   gives it a key. The module clones the fragments themselves, so their literal is compiled to be cloned, and a clone
   of one of them builds the fragment again, which drops the props given to it, under React as under Melact. Unwrapped
   flattens them by their type first, as a menu that flattens its children does, so that its clones reach the
   elements inside. */
let fragments = (items, toKey, toEl) =>
  Belt.Array.map(items, item => <React.Fragment key={toKey(item)}> {toEl(item)} </React.Fragment>);

let keyed = (items, toKey, toEl) => React.array(fragments(items, toKey, toEl));

[@react.component]
let make = (~names) => {
  let cloned =
    fragments(names, name => name, name => <i className={"keyring-" ++ name} />)
    ->Belt.Array.map(child => React.cloneElement(child, Js.Obj.empty()));
  <div className="keyring"> {React.array(cloned)} </div>;
};
