#!/usr/bin/env python3
"""
Read-only App Store Connect review status.

Prints everything needed to answer "is the release live, in review, or
rejected?" — App Store versions with their review states, the review
submissions that carry them, and the review detail (contact / notes) that was
last submitted. It performs GET requests only: it never uploads, submits,
cancels or edits anything.

Usage: python3 scripts/asc_review_status.py [--bundle-id club.foodshare.audiobookphile]
"""

import argparse
import sys

from distribute import api_request, get_app, get_asc_credentials  # noqa: F401


def show(title: str) -> None:
    print(f"\n=== {title} ===")


def main() -> int:
    parser = argparse.ArgumentParser(description="Read-only App Store Connect review status")
    parser.add_argument("--bundle-id", default="club.foodshare.audiobookphile")
    args = parser.parse_args()

    get_asc_credentials()

    app = get_app(args.bundle_id)
    app_id = app["id"]
    attrs = app.get("attributes", {})
    print(f"App: {attrs.get('name')} (ID: {app_id}, Bundle: {attrs.get('bundleId')}, "
          f"SKU: {attrs.get('sku')}, Primary locale: {attrs.get('primaryLocale')})")

    # --- App Store versions and their review states -------------------------
    show("App Store Versions (all platforms, newest first)")
    versions = api_request(
        "GET",
        f"/apps/{app_id}/appStoreVersions?limit=20",
    ).get("data", [])
    if not versions:
        print("  (none — the app has never had an App Store version)")
    for v in versions:
        a = v.get("attributes", {})
        print(f"  - {a.get('platform')} {a.get('versionString')}: state={a.get('appStoreState')}"
              f" created={a.get('createdDate')} releaseType={a.get('releaseType')}"
              f" id={v['id']}")

    # --- Review submissions (what was actually sent to App Review) ---------
    show("Review Submissions")
    try:
        subs = api_request("GET", f"/reviewSubmissions?filter[app]={app_id}&limit=10").get("data", [])
    except Exception as exc:  # endpoint may be unavailable for old keys
        print(f"  (review submissions unavailable: {exc})")
        subs = []
    if not subs:
        print("  (none)")
    for s in subs:
        a = s.get("attributes", {})
        print(f"  - submission {s['id']}: state={a.get('state')} platform={a.get('platform')}"
              f" submitted={a.get('submittedDate')}")
        items = api_request("GET", f"/reviewSubmissions/{s['id']}/items?limit=10").get("data", [])
        for it in items:
            ia = it.get("attributes", {})
            print(f"      item {it['id']}: state={ia.get('state')} type={it.get('type')}")

    # --- Review detail per version (notes + demo account) ------------------
    show("Review Detail per version")
    for v in versions[:5]:
        a = v.get("attributes", {})
        try:
            detail = api_request("GET", f"/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
        except Exception as exc:
            print(f"  - {a.get('versionString')}: (no review detail: {exc})")
            continue
        if not detail:
            print(f"  - {a.get('versionString')}: (no review detail submitted)")
            continue
        d = detail.get("attributes", {})
        print(f"  - {a.get('versionString')}: demoAccountRequired={d.get('demoAccountRequired')}"
              f" contact={d.get('contactFirstName')} {d.get('contactLastName')}"
              f" <{d.get('contactEmail')}> phone={d.get('contactPhone')}")
        notes = (d.get("notes") or "").strip()
        if notes:
            print("      notes: " + notes.replace("\n", "\n      "))

    # --- Store listing readiness for the newest version --------------------
    show("Store listing per version (localizations, screenshots, build)")
    for v in versions[:3]:
        a = v.get("attributes", {})
        locs = api_request("GET", f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=20").get("data", [])
        print(f"  - {a.get('versionString')}: created={a.get('createdDate')} "
              f"downloadable={a.get('isDownloadable')} localizations={len(locs)}")
        for loc in locs:
            la = loc.get("attributes", {})
            sets = api_request("GET", f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets?limit=20").get("data", [])
            shots = []
            for st in sets:
                sa = st.get("attributes", {})
                count = api_request("GET", f"/appScreenshotSets/{st['id']}/appScreenshots?limit=50").get("data", [])
                shots.append(f"{sa.get('screenshotDisplayType')}={len(count)}")
            print(f"      {la.get('locale')}: screenshots[{', '.join(shots) or 'none'}] "
                  f"desc={len(la.get('description') or '')}ch keywords={len(la.get('keywords') or '')}ch")
        try:
            build_rel = api_request("GET", f"/appStoreVersions/{v['id']}/build").get("data")
            if build_rel:
                print(f"      attached build: {build_rel.get('attributes', {}).get('version')} "
                      f"state={build_rel.get('attributes', {}).get('processingState')}")
            else:
                print("      attached build: NONE")
        except Exception as exc:
            print(f"      attached build: (unavailable: {exc})")

    # --- Builds on the newest version --------------------------------------
    show("Latest builds")
    builds = api_request("GET", f"/builds?filter[app]={app_id}&sort=-uploadedDate&limit=5").get("data", [])
    for b in builds:
        ba = b.get("attributes", {})
        try:
            pre = api_request("GET", f"/builds/{b['id']}/preReleaseVersion").get("data") or {}
            marketing = (pre.get("attributes") or {}).get("version") or "?"
        except Exception:
            marketing = "?"
        print(f"  - build {ba.get('version')}: marketing={marketing} state={ba.get('processingState')}"
              f" expired={ba.get('expired')} uploaded={ba.get('uploadedDate')}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
