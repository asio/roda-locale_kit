# Changelog

All notable changes to roda-locale_kit. Format roughly follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this project uses
SemVer per [SemVer 2.0](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Named `*_url` helpers (from `url:` / `url_only:`) now carry the locale
  prefix; Roda builds them on the private `_*_path`, so only the path
  siblings were localized. Custom `url:` method names covered too, and
  the new `localized_absolute_url` helper is public.

## [1.0.0] - 2026-12-03

### Added

- Initial release, see the README for what the gem does
