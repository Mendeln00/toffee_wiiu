# Toffee builds for lichii-wiiu-gamepad

This branch builds [Toffee](https://github.com/Gavwalsh15/toffee_wiiu) with changes that are not in a Toffee release yet, for [lichii-wiiu-gamepad](https://github.com/Mendeln00/lichii-wiiu-gamepad). The builds are pre-releases of this fork, named after the release they start from: `v0.2.2-lichii.1`. For anything else, use the official releases.

## How it works

`.github/workflows/lichii-build.yml` runs once a day on GitHub. It takes the newest Toffee release and puts the changes from [`stack.txt`](stack.txt) on top. If the release and the changes are the same as in the last build, it stops there.

| The change | What happens |
| --- | --- |
| is not in the release | it goes into the build |
| is in the release, merged or squashed | it falls out |
| has a test, and the plain release passes it | Toffee solved the problem in another way, the change falls out |
| does not merge, or a test fails | no new build, the last one stays |

When every change has fallen out, the run fails and says so. Then the official release is enough, and this branch has done its job.

- `stack.sh` fetches and merges the changes, `test/stack_test.sh` tests it.
- `probe/` runs the tests of changes against the plain release.
- `resolutions/` holds solved merge conflicts, recorded by `git rerere`. Conflicts in `*.md` files never stop a build, both sides are kept.
- `notes.sh` writes the release notes. They say whether the board has to be flashed.

The tag of a build holds its source as a single commit, without Toffee's workflows.

## When it stops

GitHub sends a mail, and the run names the reason.

**"… does not merge on top of the changes before it".** Resolve it once and store the resolution, in Git Bash or on Linux:

```sh
git init toffee && cd toffee
../stack.sh fetch v0.2.3      # the release named in the run
../stack.sh assemble          # stops at the conflict
# edit the files, then:
git add -A && git commit --no-edit
cp -R .git/rr-cache/* ../resolutions/
```

Run `../stack.sh assemble` again until it goes through, then commit `resolutions/`. If the change is an open pull request, rebasing it does the same and helps Toffee, too.

**"The test of … does not build against this release".** Toffee changed what the test uses. Adapt the test in the branch of the change.

**"… contains or solves everything in stack.txt".** Switch back to the official release and disable the workflow.

**A test fails in "Toffee (Windows)".** The changes and the release do not fit together, although they merge. Look at the test in the log.

## Setting it up

1. In the fork, open the **Actions** tab and enable workflows. GitHub keeps them off in forks.
2. Disable Toffee's own workflows there (Build, Static Qt, Auto assign). They would run for every branch of this fork.
3. Push this branch and make it the default branch. GitHub only runs schedules from there.
4. Start **Lichii build** once by hand.

GitHub turns schedules off after 60 days without activity in the repository. The session start of lichii-wiiu-gamepad reports a run that is overdue.
