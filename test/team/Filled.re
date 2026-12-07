/* An accumulator filled by functions that write into their parameter: a local function given it, and a callback
   Belt.Option.forEach hands it to. What they write is not what they return, yet it is in the array they were given:
   each element is compiled clonable and cloned with its title. */
[@react.component]
let make = () => {
  let acc = [|<b className="filled-a" />|];
  let fill = target => Belt.Array.push(target, <i className="filled-b" />);
  fill(acc);
  Belt.Option.forEach(Some(acc), target => Belt.Array.push(target, <u className="filled-c" />));
  <div className="filled">
    {acc
     ->Belt.Array.mapWithIndex((index, child) => React.cloneElement(child, {"title": "f" ++ string_of_int(index)}))
     ->React.array}
  </div>;
};
