# terraprism for Arch Linux

Arch Linux packages for [terraprism](https://github.com/CaptShanks/terraprism), a terminal UI for
reviewing Terraform and OpenTofu plans with collapsible resources, search and syntax highlighting.
This repo keeps `terraprism-bin` on the AUR in step with upstream releases.

| Package | What you get | Install |
|---------|--------------|---------|
| [`terraprism-bin`](https://aur.archlinux.org/packages/terraprism-bin) | Upstream's prebuilt release binary. No compiler needed. | `yay -S terraprism-bin` |
| [`terraprism-git`](https://aur.archlinux.org/packages/terraprism-git) | Built from the latest `main` commit. Needs Go. | `yay -S terraprism-git` |

Both install the `terraprism` command and conflict with each other, so pick one.

## Install

With an AUR helper (`yay`, `paru`):

```bash
yay -S terraprism-bin
```

Without a helper:

```bash
git clone https://aur.archlinux.org/terraprism-bin.git
cd terraprism-bin
makepkg -si
```

Supported architectures are `x86_64` and `aarch64`.

terraprism drives Terraform or OpenTofu for its `plan`, `apply` and `state` modes, so install
whichever you use. Viewing a plan you pipe in needs neither.

```bash
sudo pacman -S opentofu   # or terraform
```

## Update

A GitHub Actions job here checks upstream once a day (06:00 UTC) and publishes new releases to
the AUR, so `terraprism-bin` is usually current within a day. Update it like any AUR package:

```bash
yay -Syu
```

`terraprism-git` rebuilds from the latest commit when you run `yay -Syu --devel`.

Do not use `terraprism upgrade`. It tries to overwrite `/usr/bin/terraprism`, which pacman owns:
as your user it fails with permission denied, and as root it leaves pacman's file database out of
date. To silence the "Update available" notice, set this in your shell profile:

```bash
export TERRAPRISM_SKIP_UPDATE_CHECK=1
```

## Uninstall

```bash
sudo pacman -Rns terraprism-bin   # or terraprism-git
```

Plan and apply history stays in `~/.terraprism/`. Delete it by hand if you want it gone.

## First run

```bash
terraprism apply                         # run plan, review it, press a to apply
terraprism plan -- -var-file=prod.tfvars # args after -- go to terraform/tofu
terraform plan -no-color | terraprism    # view piped plan output
TERRAPRISM_TOFU=1 terraprism plan        # use OpenTofu instead of Terraform
```

Inside the viewer, `j`/`k` move, `Enter` expands a resource, `/` searches and `q` quits.
`terraprism --help` lists every command and key. Full docs:
<https://github.com/CaptShanks/terraprism#readme>

`terraprism --version` from the v0.13.0 release prints `v0.12.0`. That is an upstream bug (the
version constant was not bumped for the tag). The binary is the v0.13.0 release.

## Reporting problems

Bugs in terraprism itself (crashes, wrong plan rendering, UI issues) go to
<https://github.com/CaptShanks/terraprism/issues>. Problems with the Arch package (build or install
failures, an outdated version) go to an issue in this repo or a comment on the AUR page.

## Maintainer notes

The workflow is `.github/workflows/update-aur.yml`. It runs `scripts/update.sh`, which reads `url=`
and the `source_<arch>=` lines from `PKGBUILD`, bumps `pkgver`, takes the binary sums from
upstream's `checksums.txt`, and rehashes the LICENSE and README fetched from the tag. Then it builds
in an `archlinux` container, commits and tags the bump here, and pushes to the AUR.

It needs three repo secrets: `AUR_SSH_PRIVATE_KEY` (a deploy key used only for this package),
`AUR_USERNAME` and `AUR_EMAIL`. To republish without a new release:

```bash
gh workflow run update-aur.yml -f force=true
```
