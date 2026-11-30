# Releasing frame

Needs `gh` (signed in), a frame checkout on a clean, pushed `main` with green
CI, and a file with the release notes.

1. Dry run. Checks everything, creates nothing:

   ```bash
   FRAME_REPO=path/to/frame scripts/release.sh --check 0.2.0 notes.md
   ```

2. Release. Asks you to type the version, then tags `main`, pushes the tag and
   publishes the GitHub release. It refuses if the tag or release exists:

   ```bash
   FRAME_REPO=path/to/frame scripts/release.sh 0.2.0 notes.md
   ```

3. It goes on to `scripts/bump-formula.sh 0.2.0`, which downloads the tag's
   archive, fills in the url and sha256, and asks before it writes. That script
   also runs on its own, for example if step 2 stopped halfway.

4. Push the formula change to a branch, open a pull request, and merge it when
   CI passes.

5. Check what users get:

   ```bash
   brew update
   brew install scoop206/tap/frame   # or: brew upgrade scoop206/tap/frame
   frame --version
   ```

A bad release is fixed by a new version. Tags are never moved: the formula's
sha256, and everyone's download cache, belong to the old contents.

## Before a tag exists

To run the tap's CI on a frame commit that isn't tagged yet, point the formula
at it. The commit must be on frame's `main` on GitHub:

```bash
scripts/bump-formula.sh --commit FULL_SHA 0.2.0
```

That writes `archive/FULL_SHA.tar.gz` and an explicit `version "0.2.0"`. Once
v0.2.0 is tagged, `scripts/bump-formula.sh 0.2.0` (step 3 runs it) puts the
tagged url and sha256 in and drops the version line. Do that before anyone
installs: brew would not upgrade a pre-release 0.2.0 to the real one.

## The first release

The formula ships with a placeholder sha256, so CI can't pass until it is
replaced, either by a commit (above) or by the release (steps 1 to 3).
