/* A callback that gives a label of a type that holds no element it can see (an abstract editor) to a function of
   each item, and returns the element of the item, which Listing.keyed puts in a keyed fragment and Flattened flattens
   and clones. The label is not cloned: Main, which gives its own editor, would
   not typecheck with React.unclonable around it. */
type editor;

type item = {
  label: string,
  onToggle: editor => unit,
};

[@react.component]
let make = (~editor: editor, ~items: array(item)) =>
  <Flattened>
    {Listing.keyed(items, item => item.label, ({label, onToggle}) =>
       <button className="toggled" onClick={_ => onToggle(editor)}> {React.string(label)} </button>
     )}
  </Flattened>;
