# Publishing wdrive

Use a Mac with Xcode, a Developer ID Application certificate, Python 3, uv and the
GitHub CLI. The GitHub account needs permission to publish releases and configure
Pages on kemuri/wdrive. The DMG layout uses dmgbuild 2.0.0 via uv.

1. Update both version keys in `Resources/Info.plist`. Prepend the new version,
   title and changes to `site/releases.json`. Keep older entries for the release archive.
2. Run `Scripts/deploy.sh --check` to test and build a signed local image without
   installing, notarizing or publishing. Open `build/site/index.html` to preview it.
   To refresh the checked-in HTML previews, run
   `python3 Scripts/site.py --sync --app build/release/wdrive.app`.
3. Commit the release inputs and push main. The deploy script checks this before publishing.
4. Run `Scripts/deploy.sh --publish`. Use the default Keychain profile named `wdrive`
   or set `WDRIVE_NOTARY_PROFILE` to your Apple notarization profile name.
   To create one, run `xcrun notarytool store-credentials wdrive` interactively.

The script tests and builds the universal app, signs it, submits the app and DMG
to Apple, staples both tickets and checks Gatekeeper. It publishes the version
as a GitHub release with a stable asset name, `wdrive.dmg`. It checks the latest
download before pushing the two HTML pages, icon, social images and .nojekyll to gh-pages.

Both addresses serve the same Pages build. Leave the GitHub Pages custom domain
blank and keep CNAME out of the publishing branch so `https://kemuri.github.io/wdrive/`
stays available directly. The Vercel project `kemuri/wdrive` serves
`https://wdrive.kemuri.xyz/` through the rewrites in `Scripts/pages-proxy/vercel.json`.
Only changes to the routing rules need a Vercel deployment. Deploy that directory
alone to the existing project. Keep the DNS record pointed at the project's
recommended CNAME. Canonical and social links use the custom address.

The 1200 × 630 PNGs in `site/options/16-hello/` are the social previews for the
homepage (`share.png`) and release notes (`share-notes.png`). The site builder writes
the Open Graph and X card tags for each page.
The published chart uses the actual app bundle size. Review CPU and memory
estimates separately when changing those claims.

For a website-only update or a retry after the GitHub release succeeded, run
`Scripts/deploy.sh --pages-only` from the pushed main commit. The current version
must match GitHub's latest release. This mode uses the size recorded in the source HTML.

The app icon and header share the Contact vector in `Resources/Contact.svg`.
After replacing that vector, run `swift Scripts/make-icon.swift` to refresh the
development icon. Release builds regenerate it directly.
