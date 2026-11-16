.PHONY: stow unstow brew-install brew-dump submodules
HOSTNAME:=$(shell hostname -s)

stow:
	stow .

unstow:
	stow -D .

brew-install:
	brew bundle install --file ./snapshots/Brewfile.${HOSTNAME};

brew-dump:
	brew bundle dump --file ./snapshots/Brewfile.${HOSTNAME}.tmp && \
		mv ./snapshots/Brewfile.${HOSTNAME}.tmp ./snapshots/Brewfile.${HOSTNAME};

submodules:
	git submodule sync && git submodule update --init --recursive;
