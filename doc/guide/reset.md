# Reset

A reset returns stored state to the state before a run. Implement `beforeRun` and `afterRun` in your law to do this. The library calls both hooks for every run, including the runs that replay and shrinking start. It calls `afterRun` also when the run or `beforeRun` failed.

If a hook throws, the library stops all runs, keeps the failure it found before, and the command exits with 2.

The hooks and `given` may return a `Future`, and the library waits for it. The library cannot see a `Future` that a hook starts and does not await. Use the `unawaited_futures` lint to find it.

## What a reset does not undo

A database rollback does not undo effects outside the database. The reset of your law does not undo these. Reset or replace them yourself.

| Effect | What to do |
| --- | --- |
| A sent HTTP request | Replace the client with a fake |
| A job on an external queue | Use a fake queue, or clear the queue in `afterRun` |
| A file on disk | Use a new temporary directory for each run, and delete it in `afterRun` |
| A global or static variable | Set it in `beforeRun`, or do not use it |
| Another connection or process | Close it in `afterRun`, or fake it |
| The clock | Pass a fake clock to the code |
| Randomness | Pass a seeded source to the code |
