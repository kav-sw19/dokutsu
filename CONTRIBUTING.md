# Contributing to Isola

**Contributions are welcome.** Isola is free and open source under the [MIT licence](LICENSE), and it gets better when people who use it send fixes, ideas and polish. You don’t need to ask first for small changes. For anything large, open an issue so we can agree the approach before you spend time on it.

## Ways to help

- **Report a bug.** Use the [bug report form](https://github.com/kav-sw19/isola/issues/new?template=bug_report.yml). Your Mac model, macOS version and Isola version (Settings → Advanced) help most.
- **Suggest a feature.** Use the [feature request form](https://github.com/kav-sw19/isola/issues/new?template=feature_request.yml). Tell us the problem you want solved, not only the solution.
- **Fix something.** Issues labelled `good first issue` are a good place to start, but any open issue is fair game. Comment on it so others know you’re on it.
- **Improve the docs.** Clearer wording in the [README](README.md) or [user guide](docs/Guide.md) counts as a real contribution.
- **Test on Intel Macs.** Intel builds ship in every release but aren’t tested on real hardware. Reports either way help.

## Making a change

1. Fork the repository and create a branch from `main`.
2. Set up and build. [Development.md](docs/Development.md) has the commands and a map of the code:

   ```bash
   swift test
   ./scripts/build-app.sh
   open build/Isola.app
   ```

3. Keep the pull request focused on one change. Add a test in `Tests/NotchCoreTests` for logic changes. Pure logic goes in `Sources/NotchCore` so it can be tested.
4. For UI changes, check light and dark themes, a picture theme, long text and Reduced Motion. Add before and after screenshots.
5. Write commit messages in the [Conventional Commits](https://www.conventionalcommits.org/) style, for example `fix(shelf): keep files after a restart`.
6. Open the pull request and fill in the template.

## Privacy in screenshots and logs

Isola shows your clipboard, calendar, files and terminal commands. Before you attach a screenshot, video or log, make sure it shows **sample data**, not your own. Don’t paste secrets, tokens or personal details into issues.

## Security

If you find a security problem, please don’t open a public issue. Use [private vulnerability reporting](https://github.com/kav-sw19/isola/security/advisories/new) instead.

## Licence

By contributing, you agree that your contribution is released under the project’s [MIT licence](LICENSE).
