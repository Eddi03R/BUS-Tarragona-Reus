#!/usr/bin/env python3
"""Associa una build di TestFlight alla versione iOS e la invia alla revisione (produzione).

Variabili: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, VERSION_STRING (es. 1.0.2), BUILD_NUMBER (es. 25).
Prerequisiti: build elaborata (VALID) e versione in preparazione in App Store Connect
(la crea/aggiorna già ios-release.yml). Il rilascio dopo l'approvazione dipende dall'impostazione
della versione (manuale o automatico): lo stampa. Esce con errore se qualcosa non va.
"""
import json, os, sys, time, urllib.request, urllib.error
import jwt

BUNDLE_ID = "app.lumelabs.bustarragona"
BASE = "https://api.appstoreconnect.apple.com"

def token():
    key = open(os.environ["ASC_KEY_PATH"]).read()
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})

def call(method, path, body=None):
    req = urllib.request.Request(BASE + path, method=method, data=json.dumps(body).encode() if body else None)
    req.add_header("Authorization", "Bearer " + token())
    req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        raise SystemExit(f"{method} {path}: {e.code} {e.read()[:4000].decode(errors='replace')}")

vs, bn = os.environ["VERSION_STRING"], os.environ["BUILD_NUMBER"]
app = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}")["data"][0]["id"]
states = "PREPARE_FOR_SUBMISSION,DEVELOPER_REJECTED,REJECTED,METADATA_REJECTED"
versions = [v for v in call("GET", f"/v1/apps/{app}/appStoreVersions?filter[appStoreState]={states}")["data"]
            if v["attributes"]["versionString"] == vs]
if not versions:
    raise SystemExit(f"Nessuna versione {vs} in preparazione in App Store Connect.")
ver = versions[0]
print("Versione", vs, "stato", ver["attributes"]["appStoreState"], "rilascio", ver["attributes"].get("releaseType"))

builds = call("GET", f"/v1/builds?filter[app]={app}&filter[version]={bn}&filter[preReleaseVersion.version]={vs}")["data"]
if not builds:
    raise SystemExit(f"Build {bn} della versione {vs} non trovata.")
b = builds[0]
if b["attributes"].get("processingState") != "VALID" or b["attributes"].get("expired"):
    raise SystemExit(f"Build {bn} non pronta: {b['attributes'].get('processingState')} (scaduta: {b['attributes'].get('expired')}).")
call("PATCH", f"/v1/appStoreVersions/{ver['id']}/relationships/build", {"data": {"type": "builds", "id": b["id"]}})
print(f"Build {bn} associata alla versione {vs}.")

open_subs = call("GET", f"/v1/apps/{app}/reviewSubmissions?filter[state]=READY_FOR_REVIEW&filter[platform]=IOS")["data"]
if open_subs:
    sub = open_subs[0]  # una bozza rimasta da un tentativo precedente: si riusa
else:
    sub = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
               "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items")["data"]
if not items:
  call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
       "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
       "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
res = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"],
           "attributes": {"submitted": True}}})
print("Inviata alla revisione. Stato:", res["data"]["attributes"].get("state"))
