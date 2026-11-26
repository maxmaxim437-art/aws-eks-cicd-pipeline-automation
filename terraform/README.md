# Infrastructure – Terraform (AWS EKS)

Terraform code that provisions the AWS infrastructure for the project:
VPC, EKS cluster, private node group, ECR and IAM.

## Architecture

```
                          Internet
                             │
                    ┌────────▼─────────┐
                    │ Internet Gateway │
                    └────────┬─────────┘
VPC 10.0.0.0/22              │
┌────────────────────────────┼────────────────────────────┐
│                  ┌─────────▼─────────┐                  │
│                  │   ALB (Ingress)   │                  │
│                  └─────────┬─────────┘                  │
│        AZ-a                │                AZ-b        │
│  ┌──────────────────┐      │      ┌──────────────────┐  │
│  │ public-a  /26    │      │      │ public-b  /26    │  │
│  │ NAT Gateway      │      │      │                  │  │
│  └────────▲─────────┘      │      └──────────────────┘  │
│           │ outbound only  │                            │
│  ┌────────┴─────────┐      │      ┌──────────────────┐  │
│  │ private-a /24    │◄─────┴─────►│ private-b /24    │  │
│  │ EKS nodes + pods │             │ EKS nodes + pods │  │
│  └──────────────────┘             └──────────────────┘  │
│        S3 Gateway Endpoint (free, for ECR layers)       │
└─────────────────────────────────────────────────────────┘
   EKS control plane (managed by AWS)      ECR repository
```

## Folder structure

```
terraform/
├── bootstrap/      # S3 bucket for the remote state (run once)
├── modules/
│   ├── vpc/        # VPC, subnets, IGW, NAT, routes, S3 endpoint
│   ├── eks/        # EKS cluster, node group, add-ons, IAM, KMS
│   ├── ecr/        # ECR repository + lifecycle policy
│   └── github-oidc/  # GitHub Actions -> AWS with OIDC (no stored keys)
└── envs/
    └── dev/        # The dev environment - wires the modules together
```

**Modules** describe *how* to build a component; **envs** decide *with which values*.
Adding a `prod` environment means a new folder with different values, not new code.

## What gets created

| Component | Details |
|---|---|
| **Remote state** | S3 bucket: versioning, encryption, public access blocked, TLS only, native locking (`use_lockfile`) |
| **VPC** | `10.0.0.0/22`, 2 AZs, one public + one private subnet per AZ |
| **Internet access** | Internet Gateway (public), single NAT Gateway (private, outbound only) |
| **S3 Gateway Endpoint** | Free; ECR image layers bypass the NAT (cost) |
| **EKS** | Kubernetes `1.36`, Access Entries, secrets encrypted with KMS, audit log (7 days), standard support only |
| **Add-ons** | `vpc-cni`, `kube-proxy`, `eks-pod-identity-agent`, `coredns` |
| **Node group** | One managed node group in the **private** subnets, `t3.medium`, 1–3 nodes |
| **ECR** | Immutable tags, scan on push, lifecycle policy (keep last 10) |
| **IAM** | Cluster role, node role, AWS Load Balancer Controller role (Pod Identity) |
| **GitHub OIDC** | OIDC provider + role for GitHub Actions, trusted only for `maxmaxim437-art/aws-eks-cicd-pipeline-automation` on `main`; ECR push to one repo, `eks:DescribeCluster`, Kubernetes admin **only in namespace `maxim-app`** |

## Design decisions

| Decision | Reason |
|---|---|
| **Single node group, private subnets only** | The assignment asks for one node group per subnet. Deliberate deviation for **security**: no node is reachable from the internet; only the ALB is public. A public node group can be added with a few lines if needed. |
| 2 subnets per tier (2 AZs) | EKS requires subnets in at least 2 AZs; also gives high availability |
| Larger private subnets | With VPC CNI every pod gets a real VPC IP |
| Single NAT Gateway | Saves ~$33/month; trade-off: AZ-a failure stops outbound traffic of private subnets. In production: one NAT per AZ |
| Locked default security group | No resource gets accidental access |
| IMDSv2 required, encrypted gp3 disks | Node hardening; gp3 is ~20% cheaper than gp2 |
| No SSH, SSM instead | No open port 22 |
| `AmazonEC2ContainerRegistryPullOnly` | Nodes can only pull images (least privilege) |
| Pod Identity for the LB controller | AWS permissions only for one ServiceAccount, not the whole node |
| `upgrade_policy = STANDARD` | Never slip into paid Extended Support |

## Prerequisites

- AWS account + AWS CLI configured (`aws sts get-caller-identity` works)
- Terraform `>= 1.10`
- kubectl, Helm

## Deploy

### 1. Bootstrap the remote state (once)
```bash
cd terraform/bootstrap
terraform init
terraform apply
terraform output -raw backend_config
```

### 2. Configure the backend
Paste the printed block into `terraform/envs/dev/backend.tf`
(or replace `<ACCOUNT_ID>` in the bucket name).

### 3. Deploy the infrastructure
```bash
cd terraform/envs/dev
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```
Takes about 15 minutes (the EKS control plane is the slow part).

### 4. Connect kubectl
```bash
$(terraform output -raw configure_kubectl)
kubectl get nodes
```

### 5. Useful outputs
```bash
terraform output
terraform output -raw ecr_repository_url
```

### 6. Connect GitHub Actions
```bash
terraform output github_repository_variables
```
Add each key/value in GitHub: **Settings → Secrets and variables → Actions → Variables**
(`AWS_REGION`, `AWS_ROLE_ARN`, `ECR_REPOSITORY`, `EKS_CLUSTER_NAME`).
None of them is secret – there are **no AWS keys** in GitHub.

If the GitHub OIDC provider already exists in the account, apply with
`-var="create_github_oidc_provider=false"`.

## Customizing

Override any variable on the command line or in a `terraform.tfvars` file:
```hcl
aws_region                   = "eu-central-1"
node_instance_types          = ["t3.large"]
endpoint_public_access_cidrs = ["<your-ip>/32"]   # restrict the Kubernetes API
```

## Cost estimate (us-east-1)

| Resource | ~ USD / month |
|---|---|
| EKS control plane | 73 |
| 2 × t3.medium nodes | 60 |
| NAT Gateway (+ data) | 33+ |
| ALB | 16+ |
| EBS, ECR, S3, KMS, logs | < 5 |
| **Total** | **~190 (~6 per day)** |

## Destroy (important – stops the costs)

The ALB is created by the AWS Load Balancer Controller, **not** by Terraform.
Delete it first, otherwise the VPC cannot be destroyed:

```bash
helm uninstall <app-release> -n <namespace>   # removes the Ingress -> ALB
cd terraform/envs/dev
terraform destroy
```

Finally (optional) remove the state bucket: empty it including all versions,
then `terraform destroy` in `terraform/bootstrap`.
