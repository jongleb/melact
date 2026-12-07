/* Functions that clone their parameter behind an interface: callers read Hidden.rei, so the clone is plain only where
   the .rei says, by hand, that the parameter reaches it. Not mounted. */
[@alert "-unsupported"];

let undeclared = element => React.cloneElement(element, {"title": "undeclared"});

let declared = element => React.cloneElement(element, {"title": "declared"});
