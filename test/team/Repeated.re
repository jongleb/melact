/* Refs made in loops of constant length, as a downstream component makes them, opted out of the order check with
   react-rules-of-hooks-ppx's attribute: on the call, and on the let that holds them. A click writes a different number
   in each ref, so a ref made anew, or handed to another iteration, shows. The melact build turns the hook alert into an
   error. */
let shown = refs => String.concat(",", List.map((held: React.ref(int)) => string_of_int(held.current), refs));

[@react.component]
let make = () => {
  let (clicks, setClicks) = React.useState(() => 0);
  let called = List.map(_ => [@disable_order_of_hooks] React.useRef(0), [1, 2, 3]);
  [@disable_order_of_hooks]
  let bound = Array.map(_ => React.useRef(0), [|1, 2|]);
  <button
    className="repeated"
    onClick={_ => {
      List.iteri((index, held: React.ref(int)) => held.current = (index + 1) * 10 + clicks + 1, called);
      Array.iteri((index, held: React.ref(int)) => held.current = (index + 1) * 100 + clicks + 1, bound);
      setClicks(clicks => clicks + 1);
    }}>
    {React.string(string_of_int(clicks) ++ ": " ++ shown(called) ++ " " ++ shown(Array.to_list(bound)))}
  </button>;
};
