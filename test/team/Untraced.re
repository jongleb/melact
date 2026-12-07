/* Clones the may-analysis cannot clear, each beside a label: an element that may come from JavaScript, one a
   helper of another module builds anew (Render.wrapped), and a list of literals, which is a new element itself. They stay cloneElementUntraced, while the labels are
   recorded and the literals callers give compiled clonable. An element from JavaScript given to a function that
   clones it (Decorate.decorate) is reported at the call. Not mounted. */
[@alert "-unsupported"];
[@alert "-unclonable"];

let fromJs: unit => React.element = [%raw {|function () { return null }|}];

module FromJs = {
  [@react.component]
  let make = (~children, ~flag) =>
    React.cloneElement(
      Belt.Array.getExn(Belt.Array.concat(React.Children.toArray(children), [|fromJs()|]), flag ? 0 : 1),
      {"title": "js"},
    );
};

module Wrapped = {
  [@react.component]
  let make = (~children, ~flag) =>
    React.cloneElement(flag ? children : Render.wrapped(<em />), {"title": "wrapped"});
};

module Listed = {
  [@react.component]
  let make = (~children, ~flag) =>
    React.cloneElement(flag ? children : React.array([|<em />|]), {"title": "listed"});
};

module Given = {
  [@react.component]
  let make = (~children) => <div> {Decorate.decorate(fromJs(), "given")} children </div>;
};

[@react.component]
let make = () =>
  <div>
    <FromJs flag=true> <b /> </FromJs>
    <Wrapped flag=true> <i /> </Wrapped>
    <Listed flag=true> <s /> </Listed>
    <Given> <u /> </Given>
  </div>;
