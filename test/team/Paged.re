/* A documentation page packed as a module: render gives the element of its config to a label a component clones, so
   the element is its callers' to prove, by the fact recorded in this .cmi. Its one caller is the code a first-class
   module of it is given to (Packed). */
module Floating = {
  [@react.component]
  let make = (~children) => React.cloneElement(children, {"title": "paged"});
};

let render = element => <Floating> element </Floating>;
