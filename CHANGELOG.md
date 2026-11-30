# Changelog

All notable changes to this project are recorded here.
The format follows [Keep a Changelog](https://keepachangelog.com/en-GB/1.1.0/). Versions follow [Semantic Versioning](https://semver.org/) and are released as git tags.

## [Unreleased]

### Added
- Initial scaffold: .NET 10 Web API in `server/`, React + TypeScript client in `client/`, CI, Dependabot, issue and PR templates.
- Dependabot minor and patch updates merge automatically after CI passes.
- Tests for the CI script that finds changed areas. CI runs them in the `changes` job.

### Fixed
- CI runs all jobs on the first push to a new repo made from the template. Before this fix, the `changes` job failed and CI skipped all other jobs (#35).
