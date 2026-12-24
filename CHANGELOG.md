# Changelog
All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased
### Added
- Add CodeQL code scanning workflow and README badge
- Add self-hosted Renovate (upgrade-deps-workflow.yaml, renovate.json), which runs once a day on weekdays and opens dependency update PRs before 10am on Fridays (Melbourne time) for the Gemfile, the GitHub Actions, the AEM Platform BuildEnv image, the bundler version and Renovate itself. Security updates stay with Dependabot. PRs aren't merged automatically
- Add automatic merging of Dependabot's gem PRs (deps-bot-merge-workflow.yaml), as the organisation's dependency bot GitHub App, once all checks pass. Only patch and minor updates (judged by comparing the old and new versions in the diff, so gems Gemfile.lock pulls along count too, and downgrades need a review) whose commits were all created and verified by GitHub for Dependabot, and that only change gem versions in Gemfile, Gemfile.lock and the gemspec, merge without a review; the "guard" check (deps-bot-guard-workflow.yaml) fails the other bot PRs, including GitHub Actions updates, until they are approved. Runs as a dry run until the App's key is set up and AUTOMERGE_ENABLED is true
- Add the "dependency-review" check (dependency-review-workflow.yaml), which fails PRs that add a dependency version with a known vulnerability

### Changed
- Run Renovate as the organisation's GitHub App for Renovate instead of with the RENOVATE_TOKEN personal access token. Its token lasts an hour and only works on this repo, and Renovate's commits are now created through the GitHub API, so GitHub signs them and shows them as verified
- Loosen the gemspec's runtime dependencies to ranges (retries `~> 0.0.5`, rexml `~> 3.4` and at least 3.4.4, swagger_aem `~> 4.1`, swagger_aem_osgi `~> 2.1`), so projects using ruby_aem can get their patch and minor updates without a new ruby_aem release. The Gemfile and Gemfile.lock keep the exact versions CI tests with
- Upgrade AEM Platform BuildEnv to 6.7.0

### Fixed
- Fix CI for Dependabot pull requests, which get no Actions secrets: check out with the workflow's read-only GITHUB_TOKEN instead of a secret token

## 4.2.1 - 2026-11-16
### Changed
- Skip CI for release tags, same-repo pull requests and the release's version bump commit, cancel superseded branch runs, and add a CI job timeout
- Make the GitHub Actions workflows' GITHUB_TOKEN read-only

### Fixed
- Fix SSL enable_wait_until_ready raising a bare StandardError without AEM's response details when the Granite SSL setup fails
- Fix SSL enable_wait_until_ready failing when AEM's SSL setup can't yet connect to the starting HTTPS connector, which happens intermittently since AEM 6.5 SP26

## 4.2.0 - 2026-11-05
### Added
- Add follow_location configuration to not follow HTTP redirects by default, passed on every API call

### Changed
- Upgrade swagger_aem to 4.1.0 and swagger_aem_osgi to 2.1.0
- Upgrade aem-platform-buildenv to 6.5.0, which has RTK 4.4.0
- Upgrade release-action to 2.2.0

## 4.1.1 - 2026-10-28
### Changed
- Upgrade swagger_aem to 4.0.1 and swagger_aem_osgi to 2.0.1, which no longer follow HTTP redirects by default, so the 302 responses that exists and SAML create expect are returned

## 4.1.0 - 2026-10-21
### Added
- Add unit tests for certificate, certificate chain, saml, ssl, and truststore
- Add usage documentation for SSL
- Add unit tests checking conf/spec.yaml param names against swagger_aem and swagger_aem_osgi
- Add markdownlint and yamllint to lint, covering all hand-written YAML files and all Markdown files except CHANGELOG.md, which rtk release rewrites

### Changed
- Increase min unit test coverage to 100
- Upgrade build container to aem-platform-buildenv 6.4.1 and release-action to 2.1.0
- CI runs every check that needs no running AEM (build, all linters, install, unit tests, doc)
- make clean keeps the committed Gemfile.lock so builds use the locked dependency versions

### Removed
- Remove yaml-lint (replaced by yamllint), unused binstubs, and the obsolete gh-pages doc-publish and tools Makefile targets

### Fixed
- Fix request parameter names renamed in swagger_aem 4.0.0 (jcr_content_\*, jcr_primary_type, \_operation, rep_password) which were silently dropped
- Fix param names swagger_aem never read, also before 4.0.0: combine_tags_or (now works), \_charset\_ (utf-8 now sent by package create/update), felix truststore and SAML digestMethod type hints; drop Felix Jetty json_maximumresults

## 4.0.2 - 2026-10-09
### Fixed
- Fix missing Rubygems.org trusted publisher short-lived key passing

## 4.0.1 - 2026-10-09
### Fixed
- Fix missing build for publishing workflow

## 4.0.0 - 2026-10-09
### Added
- Added the possibility to configure the aliasUpdate for a replication flush agent.
- Add rexml dep declaration since it's no longer bundled within Ruby

### Changed
- Simplify GitHub Actions release workflows to not use custom action
- Upgrade dependencies to latest
- Increase min Ruby support to 4.0
- Disable inline Style/HashLikeCase and Style/FormatStringToken
- Enforce MFA during publishing, stop using token

### Removed
- Remove dev dependencies from gemspec

### Fixed
- Fix release workflows to use SHINEOPENSOURCE_GITHUB_TOKEN instead of SHINEWORKS_GITHUB_TOKEN, matching this repo's original token
- Fix duplicate branch when there are two rescues with same handling

## 3.17.0 - 2024-07-29
### Added
- Add relaxed SSL setting to replication agent when destination is HTTPS #RS-194

## 3.16.1 - 2022-11-30
### Fixed
- Fix inconsistent swagger_aem runtime dependency in gemspec

## 3.16.0 - 2022-11-28
### Changed
- Upgrade swagger_aem version to 3.8.0

## 3.14.0 - 2022-09-05
### Changed
- Upgrade swagger_aem version to 3.7.0

## 3.13.1 - 2021-09-29
### Fixed
- Fix ruby_aem.gemspec's swagger_aem version to 3.6.2

## 3.13.0 - 2021-09-29
### Added
- Add aem get_development_bundles_status method

## 3.12.0 - 2021-09-29
### Added
- Add bundle is_active method

## 3.11.1 - 2021-09-28
### Fixed
- Fix publish GH Action to trigger build install prior to publishing the gem

## 3.11.0 - 2021-09-28
### Added
- Add bundle info method
- Add publish and release-* GH Actions

### Changed
- Upgrade yard to 0.9.26
- Upgrade swagger_aem to 3.6.2

### Removed
- Remove Travis CI config, replaced with GH Actions

## 3.10.1 - 2020-12-01
### Changed
- Upgrade yard to 0.9.20

### Fixed
- Fixed parameter naming for ruby_aem resources using operation id `postAgent`

## 3.10.0 - 2020-09-27
### Fixed
- Fixed path update for `authorizable_keystore` & `certificate_chain` resources

## 3.9.0 - 2020-09-26
### Changed
- Upgrade swagger_aem to 3.4.0

### Fixed
- Fixed AEM Truststore deletion [#41]
- Fix bug of passing empty parameters to swagger-aem [#38]
- Fixed integration tests

## 3.8.0 - 2020-07-06
### Added
- Add waiter method for ssl resource

## 3.7.0 - 2020-05-21
### Added
- Add new api client for Granite api calls
- Add new resource to manage SSL via Granite

### Changed
- Upgrade swagger_aem to 3.3.0

## 3.6.0 - 2020-04-18
### Changed
- Update resource `config_property` to allow the configuration of all OSGI configuration nodes [#31]
- Upgrade swagger_aem to 3.2.0

## 3.4.0 - 2019-08-22
### Added
- Add new dependency swagger_aem_osgi 1.1.0 to gemspec

## 3.3.0 - 2019-08-22
### Added
- Add new api client for configmgr api calls
- Add new resource aem_configmgr
- Add new dependency swagger_aem_osgi 1.1.0

### Changed
- Change SAML Api calls to use configmgr api

## 3.2.1 - 2019-06-05
### Fixed
- Fix swagger_aem dep to 3.1.0 in gemspec

## 3.2.0 - 2019-06-04
### Changed
- Upgrade swagger_aem to 3.1.0

## 3.1.0 - 2019-06-03
### Changed
- Replace nokogiri with rexml + custom sanitisation for html and xml handlers [#26]

## 3.0.0 - 2019-05-14
### Added
- Add application configuration file containing version number

### Changed
- Upgrade swagger_aem to 3.0.0

## 2.5.1 - 2019-02-02
### Fixed
- Fix undefined method get_package_manager_servlet_with_http_info error, set swagger_aem dependency version to 2.5.0

## 2.5.0 - 2019-02-01
### Added
- Add new feature to retrieve CRX Package Manager Servlet status state shinesolutions/aem-aws-stack-builder#214

### Changed
- Update swagger_aem to 2.5.0

## 2.4.0 - 2019-01-07
### Added
- Add spec YAML syntax check to lint target
- Add new bundle configuration for Apache HTTP Components Proxy Configuration shinesolutions/aem-aws-stack-builder#235

### Changed
- Update swagger_aem to 2.4.0

## 2.3.0 - 2018-12-14
### Added
- Add feature to retrieve AEM product informations shinesolutions/swagger-aem#36

### Changed
- Update swagger_aem to 2.3.0

## 2.2.1 - 2018-12-03
### Changed
- Fix missing org_apache_felix_https_truststore param on postConfigApacheFelixJettyBasedHttpService operation

## 2.2.0 - 2018-11-23
### Added
- Add feature to manage AEM Truststore
- Add feature to manage AEM Authorizable Keystore
- Add feature to manage Certificates in AEM Truststore
- Add feature to configure SAML Authentication

### Changed
- Drop Ruby 2.2 support due to openssl 2.1.2

### Removed
- Remove run mode parameter from config property resource

## 2.1.0 - 2018-07-26
### Added
- Add feature path deletion

### Changed
- Update User & Group deletion

### Removed
- Remove support for Ruby 2.1

## 2.0.0 - 2018-06-23
### Changed
- Enable CRXDE prior to testing CRXDE status [#16]

### Removed
- Remove config runmode from config property tests

## 1.4.3 - 2018-04-19
### Added
- Add aem get_packages

## 1.4.2 - 2018-03-19
### Added
- Add get_crxde_status action
- Add verify_ssl option

### Changed
- Fix empty reply error when using https protocol

## 1.4.1 - 2018-01-22
### Changed
- Improve clarity of error message when changing the password but user does not exist
- Fix integration tests that expect default credential, host, and port
- Upgrade yard to >= 0.9.11 and nokogiri to >= 1.8.1 due to security vulnerabilities
- Change required ruby version to >= 2.1 due to nokogiri 1.8.1 requirement

## 1.4.0 - 2017-10-07
### Added
- Add aem get_install_status and get_install_status_wait_until_finished

### Changed
- Integration tests AEM instance parameters are now configurable

## 1.3.3 - 2017-08-21
### Changed
- Prevent reverse replication from triggering on modification

## 1.3.1 - 2017-07-10
### Added
- Add response code 201 as package creation success scenario [#14]

## 1.3.0 - 2017-06-01
### Added
- Add package is_empty, exists, is_built, build_wait_until_ready, get_versions methods

### Changed
- Handle String value on non-String configuration parameters

## 1.2.0 - 2017-05-26
### Changed
- Limit memory consumption when downloading large package file

### Removed
- Remove support for Ruby 1.9

## 1.1.2 - 2017-05-18
### Removed
- Remove unused cq:distribute property from flush agents

## 1.1.1 - 2017-05-12
### Changed
- Fix user and group resources find_authorizable_id action to use GET method
- Fix group#add_member missing leading slash in group path
- Ensure leading slash on user and group path for find_authorizable_id action

## 1.1.0 - 2017-05-09
### Added
- Add aem get_agents method [#8]
- Add SSL support for flush agent

## 1.0.19 - 2017-05-04
### Added
- Add user#change_password error handling [#5]
- Add DavEx Servlet config property alias keyword handling [#4]

### Changed
- Fix postConfigApacheSlingDavExServlet optional parameters [#4]

## 1.0.18 - 2017-04-19
### Added
- Add package uninstall support

## 1.0.17 - 2017-04-12
### Changed
- Allow get_aem_health_check method parameters tags and combine_tags_or  to be optional
- Allow get_aem_health_check_wait_until_ok method parameters tags and combine_tags_or to be optional

## 1.0.16 - 2017-04-11
### Added
- Add SSL support for postAgent operation
- Add AEM Health Check Servlet config support
- Add aem resource get_aem_health_check_wait_until_ok method

## 1.0.15 - 2017-04-04
### Added
- Add timeout option
- Add AEM Password Reset Activator config support

## 1.0.14 - 2017-03-24
### Changed
- Switch from deleteAgent to postAgent operation for all agents delete action

## 1.0.13 - 2017-03-24
### Added
- Add reverse replication agent resource [#6]
- Add outbox replication agent resource

### Changed
- Response 403 is considered as resource not found on user, group, flush agent, and replication agent's exists action [#9]
- Fix sling resource type on flush agent, replication agent, and reverse replication agent [#10]

## 1.0.12 - 2017-03-15
### Changed
- Allow package installation error 500 due to hotfix, service pack, and feature pack's potential false negative error

## 1.0.11 - 2017-03-15
### Added
- Add optional recursive parameter to package install

## 1.0.10 - 2017-03-15
### Added
- Add Apache Felix Jetty Based HTTP Service, Apache Sling GET Servlet, Apache Sling Referrer Filter, Apache Sling DavEx Servlet OSGI config support

## 1.0.8 - 2017-02-19
### Added
- Add package delete_wait_until_ready method

### Changed
- Allow numeric string for retry settings

## 1.0.7 - 2017-02-09
### Changed
- All retry settings are now configurable [#3]

## 1.0.6 - 2017-01-16
### Added
- Add aem resource with get_login_page_wait_until_ready method

### Changed
- Preserve ruby 1.9 and 2.0 support by setting nokogiri dependency to 1.6.x
- Fix package is_installed method to handle packages that haven't been uploaded
- Fix config property's operation in spec file
- Fix node handling in config property creation

## 1.0.2 - 2016-12-20
### Added
- Add package upload_wait_until_ready and install_wait_until_ready methods

### Changed
- Fix flush agent and replication agent initialisation parameters mix up

## 1.0.0 - 2016-11-20
### Added
- Add optional params support for flush agent and replication agent create_update [#2]
- Add response attribute to RubyAem::Result

### Changed
- Fix replication agent creation failure [#1]
- Package upload force parameter is now optional, defaults to true
- Unsuccessful action should now raise RubyAem::Error, replacing failure result
- Resource methods is_* and exists should now return boolean result data

### Removed
- Remove status attribute from RubyAem::Result
- Move resource classes to RubyAem::Resources module

## 0.9.0 - 2016-09-12
### Added
- Initial version
