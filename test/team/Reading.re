/* A function of another file that reads its labelled argument out with React.Children.toArray and returns what it
   read. No fact is written: the compiler derives (read 0, result), so a caller that gives it a list React.array makes
   clones the list's elements, never the list. */
let items = (~children) => React.Children.toArray(children);
