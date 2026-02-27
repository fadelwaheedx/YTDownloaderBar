.PHONY: check-notary-hygiene check-downloader-risk-contract check-release-risk-gates test-release

check-notary-hygiene:
	./scripts/check_notary_credential_hygiene.sh

check-downloader-risk-contract:
	./scripts/check_downloader_risk_contract.sh

check-release-risk-gates: check-notary-hygiene check-downloader-risk-contract

test-release: check-release-risk-gates
	./scripts/test_release.sh
