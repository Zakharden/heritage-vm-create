.PHONY: check plan apply apply-auto destroy destroy-auto outputs

check:
	./scripts/check.sh

plan:
	./scripts/plan.sh

apply:
	./scripts/apply.sh

apply-auto:
	./scripts/apply.sh --auto-approve

destroy:
	./scripts/destroy.sh

destroy-auto:
	./scripts/destroy.sh --auto-approve

outputs:
	terraform output

