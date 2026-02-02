# Setup Kubernetes MCP server for Claude
So Claude can answer questions and search for issues on K3s cluster. Setup creates a user, clusterrole,and it's clusterrolebindings to view resources.

Inspired by, but refactored with Claude Code : https://github.com/containers/kubernetes-mcp-server/blob/main/docs/GETTING_STARTED_KUBERNETES.md 

## Start mcp server
Add the MCP server using the `claude mcp add-json` command:

```bash
claude mcp add-json kubernetes-mcp-server \
  '{"command":"npx","args":["-y","kubernetes-mcp-server@latest","--read-only"],"env":{"KUBECONFIG":"'${HOME}'/.kube/mcp-viewer.kubeconfig"}}' \
  -s user
```

**What this does:**
- Adds the Kubernetes MCP Server to your Claude Code configuration
- Uses `npx` to automatically download and run the latest version
- Enables read-only mode for safety
- Uses the kubeconfig file you created in the Getting Started guide
- `-s user` makes it available in all your projects

## Verify Connection

After adding the MCP server, verify it's connected:

```bash
claude mcp list
```

Expected output:
```
Checking MCP server health...

kubernetes-mcp-server: npx -y kubernetes-mcp-server@latest --read-only - ✓ Connected
```
