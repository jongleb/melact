/* Shape with its helpers in other files: children flattened by Flatten.items, folded into a list of variants, and
   every other item cloned by Decorate.decorate, a plain function of another module, from a function of this file
   given by name to Belt.List.map. */
type entry =
  | Plain(React.element)
  | Titled({
      child: React.element,
      title: string,
    });

let entries = children => {
  let (_, pairs) =
    Flatten.items(children)
    ->Belt.Array.reduce((0, []), ((count, pairs), child) =>
        (
          count + 1,
          [count mod 2 == 0 ? Titled({child, title: "t" ++ string_of_int(count)}) : Plain(child), ...pairs],
        )
      );
  Belt.List.reverse(pairs);
};

let shown = entry =>
  switch (entry) {
  | Plain(child) => child
  | Titled({child, title}) => Decorate.decorate(child, title)
  };

[@react.component]
let make = (~children) =>
  <div className="across"> {entries(children)->Belt.List.map(shown)->Belt.List.toArray->React.array} </div>;
