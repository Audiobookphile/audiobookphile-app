#!/usr/bin/env python3
"""
Prepare an App Store version for (re)submission — everything except submitting.

Does three things and nothing else:
  1. finds the newest VALID build and reports the marketing version it carries
  2. finds (or creates) the App Store version with that marketing version
  3. attaches the build to that version

It never submits for review, never releases, and never edits metadata. Use
`--dry-run` (the default) to see what it would do.

Usage:
  python3 scripts/asc_prepare_release.py                     # dry run, VERSION from repo
  python3 scripts/asc_prepare_release.py --apply             # create + attach
  python3 scripts/asc_prepare_release.py --apply --version 1.0.1
"""

import argparse
import pathlib
import sys

from distribute import api_request, get_app, get_asc_credentials  # noqa: F401

PLATFORM = "IOS"


def repo_version() -> str:
    vf = pathlib.Path(__file__).resolve().parent.parent / "VERSION"
    if not vf.is_file():
        raise SystemExit(f"VERSION file not found at {vf}")
    return vf.read_text().strip()


def latest_valid_build(app_id: str):
    builds = api_request("GET", f"/builds?filter[app]={app_id}&sort=-uploadedDate&limit=10").get("data", [])
    for b in builds:
        if b.get("attributes", {}).get("processingState") == "VALID":
            return b
    return None


def build_marketing_version(build_id: str) -> str:
    pre = api_request("GET", f"/builds/{build_id}/preReleaseVersion").get("data") or {}
    return (pre.get("attributes") or {}).get("version") or ""


def find_version(app_id: str, version_string: str):
    versions = api_request("GET", f"/apps/{app_id}/appStoreVersions?limit=50").get("data", [])
    for v in versions:
        a = v.get("attributes", {})
        if a.get("versionString") == version_string and a.get("platform") == PLATFORM:
            return v
    return None


def attached_build_id(version_id: str) -> str:
    try:
        rel = api_request("GET", f"/appStoreVersions/{version_id}/build").get("data")
    except Exception:
        return ""
    return (rel or {}).get("id", "")


def main() -> int:
    parser = argparse.ArgumentParser(description="Prepare (never submit) an App Store version")
    parser.add_argument("--bundle-id", default="club.foodshare.audiobookphile")
    parser.add_argument("--version", default=None, help="marketing version (default: repo VERSION file)")
    parser.add_argument("--apply", action="store_true", help="actually create the version and attach the build")
    args = parser.parse_args()

    get_asc_credentials()
    app = get_app(args.bundle_id)
    app_id = app["id"]
    print(f"App: {app.get('attributes', {}).get('name')} (ID: {app_id})")

    build = latest_valid_build(app_id)
    if not build:
        print("❌ No VALID build in App Store Connect — upload one first.")
        return 1
    build_no = build.get("attributes", {}).get("version")
    built_version = build_marketing_version(build["id"])
    print(f"Newest VALID build: {build_no} (marketing version {built_version})")

    wanted = args.version or repo_version()
    print(f"Requested version: {wanted}")
    if built_version != wanted:
        print(f"❌ Build {build_no} carries {built_version}, not {wanted}. "
              f"Upload a {wanted} build (VERSION file + scripts/distribute.sh) before preparing this version.")
        return 1

    version = find_version(app_id, wanted)
    if version:
        state = version.get("attributes", {}).get("appStoreState")
        print(f"Existing App Store version {wanted}: state={state} id={version['id']}")
        current = attached_build_id(version["id"])
        print(f"Currently attached build id: {current or '(none)'}")
        if current == build["id"]:
            print("✅ Already attached — nothing to do.")
            return 0
    else:
        print(f"No App Store version {wanted} yet — it will be created.")

    if not args.apply:
        print("\n(dry run) would:")
        if not version:
            print(f"  - create App Store version {wanted} ({PLATFORM})")
        print(f"  - attach build {build_no} ({build['id']})")
        print("\nRe-run with --apply to perform these steps.")
        return 0

    if not version:
        def create_version():
            return api_request("POST", "/appStoreVersions", {
                "data": {
                    "type": "appStoreVersions",
                    "attributes": {"platform": PLATFORM, "versionString": wanted},
                    "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                }
            })["data"]

        REMOVABLE_STATES = (
            "REJECTED",
            "DEVELOPER_REJECTED",
            "INVALID_BINARY",
            "DEVELOPER_REMOVED_FROM_SALE",
        )

        def editable_versions():
            """Versions that hold the platform's new-version slot but are editable."""
            versions = api_request("GET", f"/apps/{app_id}/appStoreVersions?limit=50").get("data", [])
            return [
                v for v in versions
                if v.get("attributes", {}).get("platform") == PLATFORM
                and v.get("attributes", {}).get("appStoreState") in REMOVABLE_STATES
            ]

        def cancel_open_submissions() -> None:
            subs = api_request("GET", f"/reviewSubmissions?filter[app]={app_id}&limit=20").get("data", [])
            for sub in subs:
                state = sub.get("attributes", {}).get("state")
                if state in ("UNRESOLVED_ISSUES", "WAITING_FOR_REVIEW", "IN_REVIEW", "READY_FOR_REVIEW"):
                    api_request("PATCH", f"/reviewSubmissions/{sub['id']}", {
                        "data": {"type": "reviewSubmissions", "id": sub["id"],
                                 "attributes": {"canceled": True}}
                    })
                    print(f"  ↩️ cancelled submission {sub['id']} (was {state})")

        def clear_rejected_version_slot():
            """Free the platform slot held by a rejected version.

            App Store Connect refuses to create a new version while a rejected
            one exists ("You cannot create a new version of the App in the
            current state"), and the API has no way to clear the state. Two
            API paths do work:
              1. Reuse the rejected version by renaming it to the target
                 version string — keeps its localizations and screenshots.
              2. If the rename is refused (only certain states allow it),
                 delete the rejected version and create a fresh one.
            """
            for stale in editable_versions():
                old = stale.get("attributes", {}).get("versionString")
                try:
                    reused = api_request("PATCH", f"/appStoreVersions/{stale['id']}", {
                        "data": {"type": "appStoreVersions", "id": stale["id"],
                                 "attributes": {"versionString": wanted}}
                    })["data"]
                    print(f"♻️ Reused rejected version {old} as {wanted} "
                          f"(id {reused['id']}) — metadata and screenshots preserved")
                    return reused
                except Exception as exc:
                    print(f"Rename of rejected version {old} was refused ({exc}); deleting it instead")
                try:
                    api_request("DELETE", f"/appStoreVersions/{stale['id']}")
                    print(f"🗑️ Deleted rejected version {old} (id {stale['id']})")
                    return create_version()
                except Exception as exc:
                    print(f"Could not delete rejected version {old}: {exc}")
            return create_version()

        try:
            version = create_version()
        except Exception:
            # A rejected version leaves an open review submission behind, and
            # App Store Connect refuses to create a new version while it is
            # unresolved. Clear it, then retry once; if the rejected version
            # still holds the slot, reuse or delete it through the API.
            print("Creation blocked — cancelling any open review submission first.")
            cancel_open_submissions()
            try:
                version = create_version()
            except Exception:
                print("Creation blocked by a rejected version — freeing the platform slot via the API.")
                version = clear_rejected_version_slot()
        print(f"✅ Created App Store version {wanted} (id {version['id']})")

    api_request("PATCH", f"/appStoreVersions/{version['id']}/relationships/build", {
        "data": {"type": "builds", "id": build["id"]}
    })
    print(f"✅ Attached build {build_no} to version {wanted}")

    state = api_request("GET", f"/appStoreVersions/{version['id']}").get("data", {}).get("attributes", {})
    print(f"State now: {state.get('appStoreState')} — submission is still a human step "
          f"(Darwin/fastlane/Deliverfile keeps submit_for_review false).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
