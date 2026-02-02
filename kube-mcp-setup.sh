#!/bin/bash
set -e

# Default values
USER_NAME="${1:-mcp-viewer}"
NAMESPACE="${2:-mcp}"
GROUP="viewers"

# Usage help
if [[ "$1" == "-h" || "$1" == "--help" ]]; then
    echo "Usage: $0 [USER_NAME] [NAMESPACE]"
    echo ""
    echo "Sets up Kubernetes MCP viewer credentials by:"
    echo "  1. Creating namespace and RBAC (if needed)"
    echo "  2. Creating client certificates"
    echo "  3. Configuring kubectl credentials"
    echo "  4. Creating a kubectl context with the specified namespace"
    echo ""
    echo "Arguments:"
    echo "  USER_NAME   - Name for the Kubernetes user (default: mcp-viewer)"
    echo "  NAMESPACE   - Namespace for the user context (default: mcp)"
    echo ""
    echo "Examples:"
    echo "  $0                          # Uses defaults: mcp-viewer, mcp"
    echo "  $0 my-user                  # Uses: my-user, mcp"
    echo "  $0 my-user my-namespace     # Uses: my-user, my-namespace"
    echo ""
    echo "Pre-requisites:"
    echo "  - kubectl must be installed and configured"
    echo "  - The Kubernetes cluster must be accessible"
    echo "  - The local user must have permissions to create namespaces and RBAC resources using kubectl"
    exit 0
fi

echo "=== Kubernetes MCP Setup ==="
echo "User:      ${USER_NAME}"
echo "Namespace: ${NAMESPACE}"
echo ""

#------------------------------------------------------------------------------------------------------#
#  STEP 1: CREATE NAMESPACE AND RBAC
#------------------------------------------------------------------------------------------------------#
echo ">>> Step 1: Creating namespace and RBAC..."

# Create namespace if it doesn't exist
kubectl create namespace ${NAMESPACE} 2>/dev/null || echo "Namespace '${NAMESPACE}' already exists"

# Create ClusterRoleBinding for cluster-wide view access using proper YAML
# This ensures kind: User and apiGroup: rbac.authorization.k8s.io are set correctly
kubectl apply -f - <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: ${USER_NAME}-crb
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: view
subjects:
- kind: User
  name: ${USER_NAME}
  apiGroup: rbac.authorization.k8s.io
EOF

echo "RBAC configured."

#------------------------------------------------------------------------------------------------------#
#  STEP 2: CREATE CLIENT CERTIFICATES
#------------------------------------------------------------------------------------------------------#
echo ""
echo ">>> Step 2: Creating client certificates..."

# Generate private key
echo "  [1/5] Generating private key..."
openssl genrsa -out ${USER_NAME}.key 2048 2>/dev/null

# Create CSR
echo "  [2/5] Creating certificate signing request..."
openssl req -new -key ${USER_NAME}.key -out ${USER_NAME}.csr -subj "/CN=${USER_NAME}/O=${GROUP}"

# Create Kubernetes CSR resource
echo "  [3/5] Submitting CSR to Kubernetes..."
kubectl delete csr ${USER_NAME} 2>/dev/null || true

cat <<EOF | kubectl apply -f -
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: ${USER_NAME}
spec:
  request: $(cat ${USER_NAME}.csr | base64 | tr -d '\n')
  signerName: kubernetes.io/kube-apiserver-client
  usages:
  - client auth
EOF

# Approve the CSR
echo "  [4/5] Approving CSR..."
kubectl certificate approve ${USER_NAME}

# Wait for certificate and retrieve it
echo "  [5/5] Retrieving signed certificate..."
sleep 2
kubectl get csr ${USER_NAME} -o jsonpath='{.status.certificate}' | base64 -d > ${USER_NAME}.crt

# Verify certificate was created
if [ ! -s ${USER_NAME}.crt ]; then
    echo "ERROR: Certificate file is empty. CSR may not have been signed yet."
    exit 1
fi

# Cleanup CSR file
rm -f ${USER_NAME}.csr

echo "Certificates created."

#------------------------------------------------------------------------------------------------------#
#  STEP 3: GET CLUSTER DETAILS
#------------------------------------------------------------------------------------------------------#
echo ""
echo ">>> Step 3: Getting cluster details..."

# Get the current cluster API server address
API_SERVER="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')"
CLUSTER_NAME="$(kubectl config view --minify -o jsonpath='{.clusters[0].name}')"

# Get the cluster's Certificate Authority (CA) file path or data
CA_FILE="$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.certificate-authority}')"

# If CA file is not set, extract the CA data and write it to a temp file
if [ -z "$CA_FILE" ]; then
    CA_FILE="/tmp/k8s-ca-$$.crt"
    kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > "$CA_FILE"
    TEMP_CA_FILE=true
fi

echo "Cluster: ${CLUSTER_NAME}"
echo "API Server: ${API_SERVER}"

#------------------------------------------------------------------------------------------------------#
#  STEP 4: CREATE KUBECONFIG FILE
#------------------------------------------------------------------------------------------------------#
echo ""
echo ">>> Step 4: Creating kubeconfig file..."

CONTEXT_NAME="${USER_NAME}-context"
KUBECONFIG_FILE="$HOME/.kube/${USER_NAME}.kubeconfig"

# Create a new kubeconfig file with cluster configuration
kubectl config --kubeconfig="$KUBECONFIG_FILE" set-cluster ${USER_NAME}-cluster \
    --server="$API_SERVER" \
    --certificate-authority="$CA_FILE" \
    --embed-certs=true

# Set the client certificate credentials
kubectl config --kubeconfig="$KUBECONFIG_FILE" set-credentials ${USER_NAME} \
    --client-certificate=${USER_NAME}.crt \
    --client-key=${USER_NAME}.key \
    --embed-certs=true

# Define the context (links the cluster and user)
kubectl config --kubeconfig="$KUBECONFIG_FILE" set-context "$CONTEXT_NAME" \
    --cluster=${USER_NAME}-cluster \
    --user=${USER_NAME} \
    --namespace=${NAMESPACE}

# Set the new context as current
kubectl config --kubeconfig="$KUBECONFIG_FILE" use-context "$CONTEXT_NAME"

# Secure the file permissions
chmod 600 "$KUBECONFIG_FILE"

#------------------------------------------------------------------------------------------------------#
#  STEP 5: CLEANUP
#------------------------------------------------------------------------------------------------------#
echo ""
echo ">>> Step 5: Cleaning up temporary files..."

# Remove certificate files (now embedded in kubeconfig)
rm -f ${USER_NAME}.crt ${USER_NAME}.key

# Clean up temporary CA file if we created one
if [[ "$TEMP_CA_FILE" == true ]]; then
    rm -f "$CA_FILE"
fi

#------------------------------------------------------------------------------------------------------#
#  DONE
#------------------------------------------------------------------------------------------------------#
echo ""
echo "=== Setup Complete ==="
echo ""
echo "Kubeconfig file created: ${KUBECONFIG_FILE}"
echo "Context name: ${CONTEXT_NAME}"
echo ""
echo "To use this kubeconfig:"
echo "  export KUBECONFIG=${KUBECONFIG_FILE}"
echo ""
echo "Or use it directly:"
echo "  kubectl --kubeconfig=${KUBECONFIG_FILE} get pods"
echo ""
echo "To test permissions:"
echo "  kubectl --kubeconfig=${KUBECONFIG_FILE} auth can-i list pods --all-namespaces"
echo ""
