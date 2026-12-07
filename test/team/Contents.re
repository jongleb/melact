/* Literals whose props and children are unknown, given to a function that flattens them: a host literal and a
   component literal that hold an element the analysis cannot see are given to Contained.titled, which flattens and
   clones. Only a fragment's children are what flattening yields, so the
   held element is not among the elements the clone reaches and nothing is reported: the title lands on the outer
   element. A fragment of the label is flattened, and the label's element gets the title. */
module Tag = {
  [@react.component]
  let make = (~title=?, ~addon, ~children) => <span className="contents-tag" ?title> addon children </span>;
};

[@react.component]
let make = (~addon) =>
  <div className="contents">
    {Contained.titled(<b className="contents-host"> {Contained.opaque(addon)} </b>)}
    {Contained.titled(<Tag addon={Contained.opaque(addon)}> {Contained.opaque(addon)} </Tag>)}
    {Contained.titled(<React.Fragment> addon </React.Fragment>)}
  </div>;
