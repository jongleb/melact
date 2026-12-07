/* A keyed-fragment list helper over records, with an element a callback makes, which gives a field of the
   record to a component label (a component may put anything into what it is given), in a fragment Flattened
   flattens and clones. What is put into the record is not among the callback's elements: Linked compiles with no
   React.unclonable, and each link gets its title under React as under Melact. */
type mode;

type link = {
  label: string,
  mode,
};

module Mark = {
  [@react.component]
  let make = (~mode: mode) => {
    ignore(mode);
    <i className="linked-mark" />;
  };
};

[@react.component]
let make = (~links: array(link)) =>
  <Flattened>
    <>
      <b className="linked-hint" />
      {Listing.keyed(links, ({label, _}) => label, ({label, mode}) =>
         <a className="linked"> <Mark mode /> {React.string(label)} </a>
       )}
    </>
  </Flattened>;
