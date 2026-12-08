# Releasing

One version for every library: `VERSION_NAME` in `android/gradle.properties`. A release is the tag `vX.Y.Z` with
`X.Y.Z` equal to it. Pushing the tag runs `.github/workflows/release.yml`:

| Job | What it does |
|---|---|
| `version` | fails unless the tag is `v` + `VERSION_NAME` |
| `maven-central` | on macOS (Kotlin/Native builds the iOS klibs only there): `./gradlew :horizon:publishAndReleaseToMavenCentral :horizon-a2ui:publishAndReleaseToMavenCentral :horizon-openui:publishAndReleaseToMavenCentral` signs and uploads `com.horizonloop:horizon-compose` (root module + `horizon-compose-android` AAR + `horizon-compose-iosarm64` and `horizon-compose-iossimulatorarm64` klibs with their Compose resources + `horizon-compose-desktop` jar, each with sources and javadoc jars), `com.horizonloop:horizon-compose-a2ui` and `com.horizonloop:horizon-compose-openui` (the same layout: root module + `-android` AAR + `-iosarm64` / `-iossimulatorarm64` klibs + `-desktop` jar, with sources and javadoc jars) to the Central Portal and releases them |
| `swiftpm` | a throwaway package depends on `https://github.com/horizon-loop/horizon-native` at exactly `X.Y.Z` and builds `HorizonDesktop` (macOS) and `HorizonMobile` (iOS Simulator) |

SwiftPM needs nothing else: the tag is the release (SwiftPM accepts the `v` prefix).

## One-time setup (the owner, once)

### 1. Central Portal account

Sign up at <https://central.sonatype.com> with the HorizonLoop account (GitHub or e-mail login).

### 2. Verify the namespace `com.horizonloop`

1. Portal → **Namespaces** → **Add Namespace** → `com.horizonloop`.
2. The portal shows a verification key (a short random string).
3. In the DNS of `horizonloop.com`, add a **TXT** record on the root (`@`, i.e. `horizonloop.com` itself) whose value
   is that key.
4. Wait for it to resolve (`dig +short TXT horizonloop.com` shows the key), then **Verify Namespace**. The namespace
   turns *Verified*; the TXT record can be removed afterwards.

### 3. Portal user token (publishing credentials)

Portal → account menu → **View Account** → **Generate User Token**. It shows a username and a password once: they
become the GitHub secrets `MAVEN_CENTRAL_USERNAME` and `MAVEN_CENTRAL_PASSWORD`. Never use the account login itself.

### 4. Signing key (GPG)

Central rejects unsigned artifacts. Make a key for releases, publish its public half, keep the private half in the
GitHub secret only (and an offline backup):

```sh
gpg --full-generate-key            # RSA 4096, no expiry or a long one, "HorizonLoop SRL <releases@horizonloop.com>",
                                   # a strong passphrase
gpg --list-secret-keys --keyid-format=long          # note the key id (the hex after rsa4096/)
gpg --keyserver keyserver.ubuntu.com --send-keys <KEY_ID>
gpg --keyserver keys.openpgp.org --send-keys <KEY_ID>   # then confirm the e-mail keys.openpgp.org sends
gpg --armor --export-secret-keys <KEY_ID>           # the whole block, BEGIN to END lines: secret SIGNING_KEY
gpg --output horizonloop-revoke.asc --gen-revoke <KEY_ID>   # store offline with the key backup
```

Central looks the public key up on those key servers; check it is there (`gpg --keyserver keyserver.ubuntu.com
--recv-keys <KEY_ID>` from another machine) before the first release.

### 5. GitHub secrets

Repository → **Settings** → **Environments** → **New environment** `release` (the publishing job runs in it). Add
yourself as a required reviewer and limit it to tags `v*`: every publish then waits for your approval. Add these as
**environment** secrets, never repository secrets (those would reach jobs outside the gate):

| Secret | Value |
|---|---|
| `MAVEN_CENTRAL_USERNAME` | portal user token username (step 3) |
| `MAVEN_CENTRAL_PASSWORD` | portal user token password (step 3) |
| `SIGNING_KEY` | the ASCII-armored private key, the whole block (step 4) |
| `SIGNING_KEY_PASSWORD` | its passphrase |

The workflow hands them only to the publish step, as `ORG_GRADLE_PROJECT_mavenCentralUsername`,
`…mavenCentralPassword`, `…signingInMemoryKey` and `…signingInMemoryKeyPassword`, and fails before building if one is
empty. Nothing else stores them.

A repository ruleset (**Settings** → **Rules** → **Rulesets**, "Release tags") lets only admins create, move or
delete `v*` tags, and the workflow refuses a tag whose commit is not on `main` (a tag runs the workflow as it exists
at that commit).

The repository must stay public: SwiftPM clones it by URL.

## Each release

1. On `main`, with CI green: set `VERSION_NAME=X.Y.Z` in `android/gradle.properties`, the version in the README's
   Install section (the samples read `VERSION_NAME` themselves). Commit.
2. Optional dry run, on a Mac: `cd android && ./gradlew :horizon:publishToMavenLocal :horizon-a2ui:publishToMavenLocal :horizon-openui:publishToMavenLocal`, then look at
   `~/.m2/repository/com/horizonloop/horizon-compose/X.Y.Z/` (POM, `.module`); the samples build against it
   (`cd samples/android-only && ./gradlew assembleDebug`, `cd samples/desktop-jvm && ./gradlew build`,
   `cd samples/kmp && ./gradlew :androidApp:assembleDebug`, and the iOS app in `samples/kmp/iosApp`: `xcodegen`, then
   `xcodebuild build -scheme HorizonKMP -destination 'platform=iOS Simulator,id=<udid>'`).
3. Tag and push:

   ```sh
   git tag -a vX.Y.Z -m "vX.Y.Z"
   git push origin vX.Y.Z
   ```

4. Watch the **Release** workflow. In the portal (**Deployments**) the deployment goes *Validated* → *Publishing* →
   *Published*; the files reach <https://repo1.maven.org/maven2/com/horizonloop/horizon-compose/> within about 30
   minutes (search indexes later).
5. Optionally create a GitHub release from the tag with the notes.

The libraries share the version, so a release bumps all of them even if only one changed.

## When something fails

- **`version` job:** the tag does not match `VERSION_NAME`. Delete the tag (`git push origin :refs/tags/vX.Y.Z`),
  fix, tag again. Nothing was published.
- **Portal validation fails** (signature, POM, missing jar): the deployment shows the reason under **Deployments**;
  drop it there, fix, re-run the job. Nothing reached Maven Central.
- **Published already:** Maven Central versions are immutable. Fix forward with the next patch version; never move a
  tag that was published or that SwiftPM users may have resolved.
- **Manual publish** (no CI): export the four `ORG_GRADLE_PROJECT_*` variables above in a shell, then
  `cd android && ./gradlew :horizon:publishToMavenCentral :horizon-a2ui:publishToMavenCentral :horizon-openui:publishToMavenCentral` uploads without releasing; release it from the portal.
