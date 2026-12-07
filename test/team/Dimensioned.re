type dimension(_) =
  | Width: dimension(int)
  | Label: dimension(string);

[@react.component]
let make = (~width: int) => {
  let cell = (type value, dimension: dimension(value), value: value) =>
    switch (dimension) {
    | Width => <Sized tracks=[`Calc(`Add((`Px(value), `Zero))), `Named("n")] label="width" />
    | Label => <Sized label=value />
    };
  <div className="dimensioned"> {cell(Width, width)} {cell(Label, "label")} </div>;
};
