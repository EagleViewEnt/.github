# GitHub Packages Access

Shared CI authenticates NuGet and publishes eligible packages. Configure package permissions in GitHub Packages, including which consumer repositories can restore private packages. The current workflows do not read a `package-access.json` file.

## Grant consumer access

In the package settings, review inherited permissions and use **Manage Actions access** to grant the consuming repository the appropriate role when explicit access is needed. [GitHub Packages access and visibility](https://docs.github.com/en/packages/learn-github-packages/configuring-a-packages-access-control-and-visibility)

## Workflow credentials

- Give consuming workflows `packages: read`. The per-run `GITHUB_TOKEN` can read packages available to the caller repository.
- Where a sibling package requires the organization read token, make `PACKAGES_READ_TOKEN` available to the caller and use `secrets: inherit`. The [authentication action](../.github/actions/authenticate-github-packages/action.yml) prefers it when supplied.
- Publishing uses the producer's run token with `packages: write` and the release rules described in the [operator workflow](DotNet11-Migration/Operator-Workflow.md).

For a restore failure such as `NU1301` or HTTP 403, check the feed URL and source mapping, the caller's package permissions, and whether the expected read token was available to the run. [Shared workflow troubleshooting](SHARED_WORKFLOWS.md#troubleshooting)
