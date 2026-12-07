/* A keyed-fragment list helper over records, with a fragment of what a function of the same file makes of the
   record, which gives a field of it to a component label, and a divider, flattened and cloned by Flattened. What
   the function puts into the record is not among the callback's elements: the fixture compiles with no
   React.unclonable, and the element and the divider each get their title under React as under Melact. */
type plan;

module Forwarded = {
  [@react.component]
  let make = (~children, ~props) => React.cloneElement(children, props);
};

type workspace = {
  name: string,
  plan,
};

module Plan = {
  [@react.component]
  let make = (~plan: plan) => {
    ignore(plan);
    <i className="workspace-plan" />;
  };
};

let renderEntry = ({name, plan}) => <span className="workspace"> <Plan plan /> {React.string(name)} </span>;

[@react.component]
let make = (~workspaces: list(workspace)) =>
  <Flattened>
    <>
      {Listing.keyed(Belt.List.toArray(workspaces), ({name, _}) => name, workspace =>
         <> {renderEntry(workspace)} <hr className="workspace-divider" /> </>
       )}
    </>
  </Flattened>;
