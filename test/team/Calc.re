module Length = {
  type length = [ | `Px(int) | `Zero];
  type calc = [ length | `Add(calc, calc) | `Calc(calc) | `Min(array(t))]
  and t = [ length | `Calc(calc) | `Min(array(t))];
};

module Track = {
  type t = [ | `Named(string) | Length.t];
};

let rec total = (calc: Length.calc) =>
  switch (calc) {
  | `Px(value) => float_of_int(value)
  | `Zero => 0.
  | `Add(left, right) => total(left) +. total(right)
  | `Calc(inner) => total(inner)
  | `Min(items) => Belt.Array.reduce(items, 0., (sum, item) => sum +. width(item))
  }
and width = (length: Length.t) =>
  switch (length) {
  | `Px(value) => float_of_int(value)
  | `Zero => 0.
  | `Calc(calc) => total(calc)
  | `Min(items) => Belt.Array.reduce(items, 0., (sum, item) => sum +. width(item))
  };

let track = (track: Track.t) =>
  switch (track) {
  | `Named(_) => 0.
  | #Length.t as length => width(length)
  };
