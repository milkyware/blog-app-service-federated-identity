# blog-app-service-federated-identity

Terraform sample for the blog post [Federated Credentials for Passwordless
App Service Authentication](https://milkyware.github.io/app-service-federated-credentials/).
A Linux App Service uses a user-assigned managed identity to impersonate a
multi-tenant Microsoft Entra application registration, so it can call Microsoft
Graph with an application permission and no client secret.

## What gets created

- A multi-tenant Entra application registration and its service principal in the home tenant
- Microsoft Graph `User.Read.All` application permission, consented in the home tenant
- A federated identity credential on the application trusting the App Service's user-assigned managed identity
- A resource group, user-assigned managed identity, App Service plan and Linux App Service (Python 3.12 stack running a minimal `python3 -m http.server 8000` command so the container stays up and SSH is available)

## Prerequisites

- Terraform 1.5 or later
- Azure CLI logged in to the home tenant with rights to create app registrations and consent Microsoft Graph app roles (Privileged Role Administrator or an equivalent custom role, plus Contributor for the subscription resources)
- Optional: administrator access to a second tenant for the multi-tenant walkthrough

## Deploy

```bash
az login
az account set --subscription "<subscription id>"
cd terraform
terraform init
terraform apply
```

The App Service receives `IDENTITY_CLIENT_ID`, `APP_CLIENT_ID` and
`TARGET_TENANT_ID` as app settings; `TARGET_TENANT_ID` defaults to the home
tenant. The providers resolve to `azuread` 3.10.x and `azurerm` 5.16.x from the
constraints in `terraform/versions.tf`.

## Verify

From the `terraform` directory, open an SSH session in the App Service:

```bash
az webapp ssh --resource-group "$(terraform output -raw resource_group_name)" \
  --name "$(terraform output -raw app_service_name)"
```

In the SSH session, download the script and run it with the Python runtime already present:

```bash
curl -fsSL https://raw.githubusercontent.com/milkyware/blog-app-service-federated-identity/main/scripts/verify.py -o verify.py
python3 verify.py
```

To test a tenant other than the configured `TARGET_TENANT_ID`, pass its ID as an argument:

```bash
python3 verify.py <tenant-id>
```

The script requests a managed identity token for `api://AzureADTokenExchange`,
exchanges it for a Microsoft Graph token in the home tenant and, when
`TARGET_TENANT_ID` names another tenant, in that tenant too. Each run prints the
token's scopes and lists the users in the directory. No client secret is created or stored.

## Consent a second tenant

Set the second tenant ID and apply again to update `TARGET_TENANT_ID` and
produce its admin consent URL:

```bash
terraform apply -var "target_tenant_id=<second tenant id>"
terraform output -raw admin_consent_url
```

Open that URL as an administrator of the second tenant with permission to consent Microsoft Graph app roles (Privileged Role Administrator or an equivalent custom role), and approve the prompt. This creates the service principal there and grants the configured permission. Then repeat
the SSH verification; the script calls Microsoft Graph in the second tenant. If
the tenant has not consented, the token exchange fails with `AADSTS7000229`
(missing service principal in the tenant).

## Clean up

```bash
terraform destroy
```

If a second tenant consented to the application, remove that tenant's enterprise
application separately.
