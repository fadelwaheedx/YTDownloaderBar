.PHONY: check-notary-hygiene check-downloader-risk-contract test-release

check-notary-hygiene:
	./scripts/check_notary_credential_hygiene.sh

check-downloader-risk-contract:
	./scripts/check_downloader_risk_contract.sh

test-release: check-notary-hygiene check-downloader-risk-contract
	./scripts/test_release.sh
