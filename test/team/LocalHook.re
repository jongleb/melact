type data('a) = {
  rows: list('a),
  count: int,
};

let joined = (~toLabel: 'a => string, d: data('a)) => String.concat(",", List.map(toLabel, d.rows));

[@react.component]
let make = (~label: string) => {
  let (count, setCount) = React.useState(() => 0);
  let counted = (d: data(_)) => d.count;
  let useKind: type a. (~toLabel: a => string, ~rows: list(a)) => string =
    (~toLabel, ~rows) => {
      let renders = React.useRef(0);
      renders.current = renders.current + 1;
      let d = {rows, count: List.length(rows)};
      string_of_int(counted(d)) ++ ":" ++ joined(~toLabel, d);
    };
  let named = useKind(~toLabel=name => name, ~rows=[label, label]);
  let numbered = useKind(~toLabel=string_of_int, ~rows=[count]);
  <button className="local-hook" onClick={_ => setCount(count => count + 1)}>
    {React.string(named ++ "/" ++ numbered)}
  </button>;
};
