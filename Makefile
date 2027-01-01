.PHONY: stow unstow brew-install brew-dump submodules
HOSTNAME:=$(shell hostname -s)

# Explicitly create these dirs to avoid creds / temp state showing up in git diff
STOW_REAL_DIRS := \
	~/.cargo \
	~/.local/bin \
	~/.local/share \
	~/.config/pi/agent/extensions \
	~/.config/rex \
	~/.config/openlogi

stow:
	mkdir -p $(STOW_REAL_DIRS)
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
