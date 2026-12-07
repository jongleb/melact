/* A child-flattening helper and a component that clones every child it flattens, as a menu component does: given a
   fragment of literals, and an element from Optional.renderDefaultNull with a render function written in the call.
   The exact trace cannot see either as JSX; the may-analysis can, so the callers are not reported and the literals
   are compiled clonable. No fact is written on flatten: the compiler derives (items 0, result) from the getters.
   Under React the fragment is flattened here; under Melact React.Children.toArray reads through it. */
module Element = {
  type elementType;
  [@mel.get] external type_: React.element => elementType = "type";
  [@mel.get] [@mel.scope "props"] external children: React.element => React.element = "children";
};

[@mel.module "react"] external fragment: Element.elementType = "Fragment";

let rec flatten = children =>
  React.Children.toArray(children)
  ->Belt.Array.reduce([||], (flat, child) =>
      if (Element.type_(child) === fragment) {
        Belt.Array.concat(flat, flatten(Element.children(child)));
      } else {
        Belt.Array.push(flat, child);
        flat;
      }
    );

[@react.component]
let make = (~children) =>
  <div className="flattened">
    {flatten(children)
     ->Belt.Array.mapWithIndex((index, child) => React.cloneElement(child, {"title": "t" ++ string_of_int(index)}))
     ->React.array}
  </div>;
