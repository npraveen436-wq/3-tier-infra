# 3-Tier AWS Architecture — Terraform + GitHub Actions

One-shot deployment of a classic 3-tier web app on AWS, fully matching the
manual runbook: custom VPC, 5 chained security groups, S3 code bucket,
SSM-enabled IAM role, RDS MySQL, app tier behind an **internal** ALB, web
tier behind an **internet-facing** ALB, Auto Scaling Groups for both tiers,
ACM HTTPS, and a Route53 record on your existing domain.

```
Internet
   │  https://boom.pravincloud.click   (Route53 A-alias)
   ▼
[ External ALB ]  (public subnets, 80→443 redirect, ACM cert on 443)
   ▼
[ Web ASG : nginx + React ]  (public subnets)   ── /api/ ──▶
                                                            ▼
                                              [ Internal ALB ] (app subnets)
                                                            ▼
                                              [ App ASG : Node.js :4000 ]
                                                            ▼
                                              [ RDS MySQL ] (db subnets, private)
```

## What gets created
- **VPC** `192.168.0.0/16` — 2 public, 2 app (private), 2 db (private) subnets across 2 AZs, 1 NAT gateway.
- **Security groups** (chained, least-privilege): WebALB → Web → AppALB → App → Database.
- **S3** private, versioned, encrypted bucket for code/artifacts.
- **IAM role + instance profile** with `AmazonSSMManagedInstanceCore` (connect via Session Manager — no bastion, no key pair) + scoped S3 read.
- **RDS MySQL 8.0** (`my3tierdb`), private, encrypted, with subnet group across the db subnets.
- **App tier** launch template + ASG; bootstraps Node 16 + pm2, pulls app code, writes `DbConfig.js`, creates the `transactions` table, starts on `:4000`. Fronted by an internal ALB (`/health` checks).
- **Web tier** launch template + ASG; builds the React app, configures nginx to serve it and proxy `/api/` to the internal ALB. Fronted by the external ALB.
- **ACM certificate** for `<subdomain>.<domain>` with automatic DNS validation in your hosted zone.
- **Route53** A-alias record → external ALB.
- **Bastion host** in a public subnet with an auto-generated SSH key (stored in SSM), plus security-group rules letting it reach the private app servers and RDS.

---

## Prerequisites (one-time)

1. **A Route53 public hosted zone** for your domain already exists (you have `pravincloud.click`). Terraform looks it up automatically.
2. **An S3 bucket for Terraform state** (kept separate from the infra). Create it once:
   ```bash
   aws s3 mb s3://<your-unique-tfstate-bucket> --region ap-south-1
   aws s3api put-bucket-versioning --bucket <your-unique-tfstate-bucket> \
     --versioning-configuration Status=Enabled
   ```
3. **GitHub repository secrets** (Settings → Secrets and variables → Actions):

   | Secret | Value |
   |---|---|
   | `AWS_ACCESS_KEY_ID` | IAM user/role key with permissions to create this stack |
   | `AWS_SECRET_ACCESS_KEY` | matching secret |
   | `DB_PASSWORD` | RDS master password, 8+ chars (e.g. `Root123456`) |
   | `TF_STATE_BUCKET` | the state bucket name from step 2 |

   > Prefer OIDC over long-lived keys for production — see note at the bottom.

---

## Deploy

Push the project to your repo (the workflow lives at `.github/workflows/deploy.yml`):

```bash
git init
git add .
git commit -m "3-tier infra"
git branch -M main
git remote add origin <your-repo-url>
git push -u origin main
```

- **Push to `main`** → runs init / validate / **apply**.
- **Pull request** → runs **plan** only (review before merge).
- **Manual run** (Actions tab → *Run workflow*) → choose **apply** or **destroy**.

First apply takes ~10–15 min (RDS is the slow part). When it finishes, the
`application_url` output gives you `https://boom.pravincloud.click`.

> Instances run their bootstrap on first boot; the site may take a couple of
> extra minutes after apply while the ASGs build, install Node, and pass health
> checks. Watch the target groups go healthy in the console, or check
> `/var/log/user-data.log` on an instance via Session Manager.

---

## Connecting to private instances

A **bastion host** is created in a public subnet. Terraform generates an SSH key
pair, puts it on the bastion + app + web instances, and stores the **private
key in SSM Parameter Store** (SecureString) so you can fetch it after the run.

Retrieve the key and connect:

```bash
# 1) Pull the private key from SSM (param name is the bastion_key_ssm_param output)
aws ssm get-parameter \
  --name "/3tier-project/bastion/private-key" \
  --with-decryption --region ap-south-1 \
  --query Parameter.Value --output text > bastion.pem
chmod 600 bastion.pem

# 2) SSH to the bastion (use the bastion_public_ip output)
ssh -i bastion.pem ec2-user@<bastion_public_ip>

# 3) From the bastion, hop to a private app server (use its private IP),
#    or query RDS directly (the mysql client is preinstalled on the bastion):
mysql -h <rds_endpoint> -u admin -p
```

For SSH agent forwarding straight to a private app server in one step:
```bash
ssh-add bastion.pem
ssh -A ec2-user@<bastion_public_ip>
ssh ec2-user@<app-private-ip>
```

> **Security:** `bastion_allowed_cidr` defaults to `0.0.0.0/0`. Set it to your
> own `x.x.x.x/32` (in `variables.tf` or a `TF_VAR_bastion_allowed_cidr` secret)
> so only you can reach the bastion. You can also skip SSH entirely and use
> **SSM Session Manager** — the instance role already allows it:
> `aws ssm start-session --target <instance-id> --region ap-south-1`.

## Customising

Edit defaults in `terraform/variables.tf` or pass `TF_VAR_*` env vars:

- `domain_name` / `subdomain` → final URL.
- `vpc_cidr`, subnet CIDRs (in `variables.tf` locals).
- `instance_type`, `db_instance_class`.
- `app_asg` / `web_asg` sizing `{ min, desired, max }`.
- `app_repo_url` → the GitHub repo the instances pull application code from.

## Local use (optional)

```bash
cd terraform
terraform init -backend-config="bucket=<tfstate-bucket>" \
  -backend-config="key=3tier/terraform.tfstate" \
  -backend-config="region=ap-south-1"
export TF_VAR_db_password='Root123456'
terraform apply
```

## Teardown

Actions → *Run workflow* → **destroy**, or locally `terraform destroy`.
(`force_destroy = true` on the code bucket and `skip_final_snapshot` on RDS make
this clean for a demo. Remove both for anything you care about.)

---

### Notes / where this differs from the manual runbook (improvements)
- **HTTPS is terminated at the ALB**, not inside nginx — avoids the redirect
  loop the runbook warns about. nginx just listens on 80 behind the ALB.
- **ASGs instead of single instances** for both tiers (the runbook adds these at
  the end anyway).
- **Bastion + SSM both available** — a key-based bastion host for SSH into the
  private app servers/RDS, *and* SSM Session Manager via the instance role if you
  prefer keyless access.
- **DB auto-created** by RDS (`db_name`); only the table is created at boot,
  idempotently (`CREATE TABLE IF NOT EXISTS`).
- **OIDC alternative:** instead of `AWS_ACCESS_KEY_ID`/`SECRET`, create an IAM
  role trusting `token.actions.githubusercontent.com`, add
  `permissions: id-token: write` to the job, and swap the credentials step to
  `role-to-assume: <role-arn>`. Recommended for real use.
