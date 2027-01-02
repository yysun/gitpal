# Agent Instructions

## Testing

- Match tests to the change. For docs, text or images, run only the tests that read the changed files, or none if no test does.
- For code, run the tests that cover the changed behavior. Run the full suite before a release, or when a change reaches across areas.
- Run each check once. Rerun only what failed or what a later edit affects.
- Run tests headless whenever possible.

## Writing the README

Before adding anything to `README.md`, ask whether leaving it out would make GitPal harder to understand, start, or use. If the answer is no, leave it out.

- Write for GitPal users. Lead with what they can accomplish, then show how.
- Keep the common path self-contained. Readers should be able to launch GitPal, review changes, and make a commit without opening a guide.
- Link only when readers need the destination for their next step. If one sentence explains it, write the sentence. Avoid linking to the same destination twice.
- Put advanced configuration, troubleshooting, and implementation details in guides under `docs/`. Keep release history in the changelog.
- When a feature changes, update the existing explanation before adding a section.
