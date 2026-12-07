[@react.component]
let make = (~tracks: option(list(Calc.Track.t))=?, ~label: string) =>
  <span className="sized">
    {React.string(
       label
       ++ Js.Float.toString(
            Belt.Option.mapWithDefault(tracks, 0., tracks => Belt.List.reduce(tracks, 0., (sum, track) => sum +. Calc.track(track))),
          ),
     )}
  </span>;
