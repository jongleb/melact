/* A popover's shape: the element given to a label its component clones (Hint) is what a function bound by let in the
   caller returns, written as JSX in that function's body and called in the label. */
[@react.component]
let make = (~label, ~children) => {
  let wrapped = (~className="thunk", ()) => <button className> children </button>;
  <Hint label> {wrapped()} </Hint>;
};
