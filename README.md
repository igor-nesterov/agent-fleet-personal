# Agents Fleet

See the maintained [Agents Fleet catalog](.github/README.md).

## MCP setup

[.mcp.json](.mcp.json) configures WorkIQ, Azure MCP, and Azure DevOps using Copilot's
portable `mcpServers` format. [.vscode/settings.json](.vscode/settings.json)
enables experimental workspace-root MCP configuration discovery in VS Code.
Install Node.js 20+ with `npx` available. For Azure DevOps, set
`AZURE_DEVOPS_ORG` to your own organization name before starting Copilot CLI,
and sign in with `az login`. For VS Code, use `${env:AZURE_DEVOPS_ORG}` if
your client requires VS Code variable syntax. No organization is selected by default.

Reload VS Code and start a new Copilot harness session. Review workspace/server
trust prompts and complete WorkIQ sign-in, license acceptance, and tenant
consent if requested. Verify with a read-only request such as: "Use WorkIQ
to find documentation about WorkIQ MCP setup." Inspect the tool call and result.
An agent's `workiq/*` tools entry allows tools; it does not install a server.
Existing user-profile MCP configuration is unchanged.

For GitHub-hosted Copilot, paste the contents of [.mcp.json](.mcp.json) into the
repository's MCP settings on GitHub; committing this file alone does not configure
the cloud agent. Cloud authentication must be configured separately.

References:
[VS Code configuration destinations](https://code.visualstudio.com/docs/agent-customization/mcp-servers#_choose-a-configuration-destination),
[Copilot CLI project configuration](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-mcp-servers#adding-per-repository-mcp-servers),
[GitHub repository MCP settings](https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/configure-mcp-servers#writing-a-json-configuration-for-mcp-servers),
[custom agent tools](https://docs.github.com/en/copilot/reference/custom-agents-configuration#tools),
and [WorkIQ setup](https://github.com/microsoft/work-iq#-alternative-standalone-mcp-installation).
