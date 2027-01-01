# The order of fixes

A fix for something slow or costly takes the first rung of this order that reaches the target:

1. Don't do it: remove work whose result nobody uses.
2. Don't repeat it: keep a result and use it again.
3. Do less: fewer rows, calls, or bytes.
4. Do it later: when the result is needed, not before.
5. Do it in parallel: run work that waits on nothing else at the same time.
6. Do it cheaper: a faster way to do the same work.
