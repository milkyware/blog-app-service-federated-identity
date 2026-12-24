#!/usr/bin/env python3
"""Prove the App Service identity can obtain a Graph token with no client secret.

Run inside an App Service SSH session. Requires the app settings
IDENTITY_CLIENT_ID, APP_CLIENT_ID and TARGET_TENANT_ID.
"""

import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

REQUIRED_SETTINGS = (
    "IDENTITY_ENDPOINT",
    "IDENTITY_HEADER",
    "IDENTITY_CLIENT_ID",
    "APP_CLIENT_ID",
    "TARGET_TENANT_ID",
)


def fail(message):
    print(message, file=sys.stderr)
    sys.exit(1)


def request_json(request):
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as error:
        body = error.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"{error.code} {error.reason}: {body}") from error
    except urllib.error.URLError as error:
        raise RuntimeError(str(error.reason)) from error


for setting in REQUIRED_SETTINGS:
    if not os.environ.get(setting):
        fail(f"{setting} is missing. Run this inside an App Service with a managed identity.")

print("1. Requesting a managed identity token for api://AzureADTokenExchange")
identity_query = urllib.parse.urlencode({
    "resource": "api://AzureADTokenExchange",
    "api-version": "2019-08-01",
    "client_id": os.environ["IDENTITY_CLIENT_ID"],
})
identity_url = f"{os.environ['IDENTITY_ENDPOINT']}?{identity_query}"
identity_request = urllib.request.Request(
    identity_url,
    headers={"X-IDENTITY-HEADER": os.environ["IDENTITY_HEADER"]},
)
try:
    identity_response = request_json(identity_request)
except RuntimeError as error:
    fail(f"Managed identity token request failed: {error}")
identity_token = identity_response.get("access_token")
if not identity_token:
    fail(f"Managed identity token request failed: {json.dumps(identity_response)}")
print(f"   token acquired ({len(identity_token)} characters)")

print(f"2. Exchanging it for a Microsoft Graph token in tenant {os.environ['TARGET_TENANT_ID']}")
token_body = urllib.parse.urlencode({
    "grant_type": "client_credentials",
    "client_id": os.environ["APP_CLIENT_ID"],
    "client_assertion_type": "urn:ietf:params:oauth:client-assertion-type:jwt-bearer",
    "client_assertion": identity_token,
    "scope": "https://graph.microsoft.com/.default",
}).encode("utf-8")
token_request = urllib.request.Request(
    f"https://login.microsoftonline.com/{os.environ['TARGET_TENANT_ID']}/oauth2/v2.0/token",
    data=token_body,
    headers={"Content-Type": "application/x-www-form-urlencoded"},
    method="POST",
)
try:
    token_response = request_json(token_request)
except RuntimeError as error:
    fail(f"Token exchange failed: {error}")
graph_token = token_response.get("access_token")
if not graph_token:
    fail(f"Token exchange returned no access token: {json.dumps(token_response)}")
print(f"   token acquired ({len(graph_token)} characters)")

print(f"3. Calling Microsoft Graph /users in tenant {os.environ['TARGET_TENANT_ID']}")
users_request = urllib.request.Request(
    "https://graph.microsoft.com/v1.0/users?$top=3&$select=displayName,userPrincipalName",
    headers={"Authorization": f"Bearer {graph_token}"},
)
try:
    users_response = request_json(users_request)
except RuntimeError as error:
    fail(f"Microsoft Graph request failed: {error}")
print(f"   returned {len(users_response.get('value', []))} users")