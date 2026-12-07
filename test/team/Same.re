/* A value bound to React.array, which carries React.array's fact into its .cmi, and a function of the same file that
   calls it, which the call analysis summarizes from it. */
let same = React.array;

let sameList = items => same(Belt.List.toArray(items));
