# hardlab VMs with Lima (https://lima-vm.io). Install: brew install lima
# Template names change as distributions release; list them with:
#   limactl start --list-templates
UBU_TEMPLATE ?= template:ubuntu-26.04
RKY_TEMPLATE ?= template:rocky-10
VM_FLAGS     ?= --cpus=2 --memory=4 --disk=20 --tty=false
VMS          := ubu rky

.PHONY: help vms ubu rky facts lint stop destroy

help:
	@echo "make vms      create and start both VMs (ubu, rky)"
	@echo "make facts    copy scripts/facts.sh into each VM and run it"
	@echo "make lint     shellcheck + shfmt on scripts/"
	@echo "make stop     stop both VMs"
	@echo "make destroy  delete both VMs (asks first)"

vms: ubu rky

ubu:
	limactl list -q | grep -qx ubu || limactl start --name=ubu $(VM_FLAGS) $(UBU_TEMPLATE)
	limactl start ubu 2>/dev/null || true

rky:
	limactl list -q | grep -qx rky || limactl start --name=rky $(VM_FLAGS) $(RKY_TEMPLATE)
	limactl start rky 2>/dev/null || true

facts:
	@for vm in $(VMS); do \
	  limactl copy scripts/facts.sh $$vm:/tmp/facts.sh && \
	  limactl shell $$vm sudo bash /tmp/facts.sh | tee docs/facts-$$vm.txt; \
	done

lint:
	shellcheck scripts/*.sh dotfiles/.bashrc
	shfmt -d -i 2 -ci -bn scripts/*.sh

stop:
	-limactl stop ubu
	-limactl stop rky

destroy:
	@read -r -p "Delete VMs ubu and rky? [y/N] " a && [ "$$a" = y ]
	limactl delete --force ubu rky
