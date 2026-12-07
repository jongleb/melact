/* Functions of the file return JSX; calls of two of them are given to Flattened, of another file, which flattens
   fragments and clones its children, one directly and one inside a fragment, and the third is rendered as is. The file neither calls React.cloneElement nor names a value whose fact
   clones. melact-ppx nominates the literals the first two return, because their calls reach the clone, and not the one
   the third returns: hinted-hint and hinted-badge are compiled clonable and get their titles under Melact as under
   React, and hinted-aside is compiled plain. */
let hint = name => <b className="hinted-hint"> {React.string(name)} </b>;

let badge = name => <em className="hinted-badge"> {React.string(name)} </em>;

let aside = name => <u className="hinted-aside"> {React.string(name)} </u>;

[@react.component]
let make = (~name) =>
  <div className="hinted">
    <Flattened> {hint(name)} </Flattened>
    <Flattened> <> {badge(name)} <i className="hinted-item" /> </> </Flattened>
    {aside(name)}
  </div>;
