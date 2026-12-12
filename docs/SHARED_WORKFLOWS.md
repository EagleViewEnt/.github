# Shared Workflows Guide

The canonical caller is `EagleViewEnt/.github/.github/workflows/dotnet-ci.yml@<ref>`. Start with the [workflow template](../workflow-templates/dotnet-ci.yml) or use [configuration-file mode](WORKFLOW_CONFIG.md).

## Caller inputs

| Input | Type | Default | Applies to |
| --- | --- | --- | --- |
| `config-file` | string | Empty | Selects configuration-file mode |
| `runner-os` | string | `windows-latest` | Build and ordinary package jobs in either mode |
| `dotnet-version` | string | Required in inline mode | Inline settings |
| `build-configuration` | string | `Release` | Inline settings |
| `run-tests` | boolean | `true` | Inline settings |
| `enable-code-coverage` | boolean | `false` | Inline settings |
| `publish-packages` | boolean | `false` | Inline settings |
| `package-projects` | string | Empty | Inline JSON array of project paths |
| `org-name` | string | Empty | Inline settings. Set to `EagleViewEnt` when publishing packages. |

The `reusable-dotnet-ci.yml` compatibility wrapper keeps its previous inputs and uses `ubuntu-latest` for ordinary builds and packages. Use `dotnet-ci.yml` to configure the runner explicitly.

## Events and permissions

- Call the workflow from `pull_request` and `push` for the branches you support. Use `workflow_dispatch` when operators need a full build.
- Enable version-tag pushes in the caller when publication is required. The template listens for `v*`. The generic package route also recognizes project version tags containing `-v` when the caller forwards them and the cohort guard permits publishing.
- Grant `contents: read` and `packages: read` for CI. Grant `packages: write` in callers that publish.
- The `GITHUB_TOKEN` is available to the called workflow. Use `secrets: inherit` in EagleViewEnt callers that need the organization `PACKAGES_READ_TOKEN` for private packages. [Package access](PACKAGE_ACCESS.md)
- Configure runner selection with `runner-os`. The validated .NET 11 publisher and cohort declaration checks use Windows separately. [Operator workflow](DotNet11-Migration/Operator-Workflow.md)

## Standalone package authentication

Use the [shared authentication action](../.github/actions/authenticate-github-packages/action.yml) after checkout and SDK setup when a custom workflow needs to restore from GitHub Packages.

```yaml
- uses: EagleViewEnt/.github/.github/actions/authenticate-github-packages@main
  with:
    github-token: ${{ secrets.GITHUB_TOKEN }}
    packages-read-token: ${{ secrets.PACKAGES_READ_TOKEN }}
    org-name: EagleViewEnt
```

Set `require-cross-repo-read: 'true'` if the custom workflow must use the organization read token. The action updates an existing NuGet source by URL or adds it when absent.

## Troubleshooting

For a skipped build, review the change detector's selected projects and the cohort declaration checks. For restore failures, verify the requested SDK and source mapping, then check package access. For a skipped publication, check the caller's event, the package setting, the tag, and the applicable cohort route. [Package access](PACKAGE_ACCESS.md) · [Operator workflow](DotNet11-Migration/Operator-Workflow.md)
