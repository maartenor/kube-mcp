# Setup Kubernetes MCP server for Claude
So Claude can answer questions and search for issues on K3s cluster. Setup creates a user, clusterrole,and it's clusterrolebindings to view resources.

Inspired by, but refactored with Claude Code, https://github.com/containers/kubernetes-mcp-server/blob/main/docs/GETTING_STARTED_KUBERNETES.md 

## Create the user and it's kubeconfig file
Run `kube-mcp-setup.sh` to setup Kubernetes MCP viewer credentials by:
1. Creating namespace and RBAC (if needed)
2. Creating client certificates
3. Configuring kubectl credentials
4. Creating a kubectl context with the specified namespace

The script will output the kubeconfig file to `${HOME}'/.kube/mcp-viewer.kubeconfig`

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
- Uses the kubeconfig file you created in the previous steps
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

## Start using claude
State claude from the cli:

```bash
claude
```

## TODO
Create a MCP that can be use by other LLMs than Claude (Code).
>  Solution: mcphost

  https://github.com/mark3labs/mcphost does exactly this:

  # Install
  go install github.com/mark3labs/mcphost@latest

  # Or download binary from releases

  Create ~/.mcp.json:
  {
    "mcpServers": {
      "kubernetes": {
        "command": "npx",
        "args": ["-y", "kubernetes-mcp-server"],
        "env": {
          "KUBECONFIG": "/path/to/mcp-viewer.kubeconfig"
        }
      }
    }
  }

  Run:
  mcphost -m ollama:llama3

  It automatically:
  - Discovers all tools from the MCP server (pods_list, namespaces_list, etc.)
  - Converts them to Ollama-compatible function calling format
  - Routes responses back