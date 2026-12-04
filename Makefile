## Makefile

all:

REPO_USER    := conao3
PACKAGE_NAME := peek
REPO_NAME    := peek.el

EMACS        ?= emacs
CASK         ?= cask

GIT_HOOKS    := pre-commit

##################################################

.PHONY: all git-hook help build lint deps test check clean

all: git-hook help

git-hook: $(GIT_HOOKS:%=.git/hooks/%)

.git/hooks/%: git-hooks/%
	cp -a $< $@

help:
	$(info )
	$(info Commands)
	$(info ========)
	$(info   - make          # Install git-hook to your local .git folder)
	$(info   - make build    # Compile Elisp files)
	$(info   - make lint     # Run package-lint and check documentation)
	$(info   - make test     # Compile Elisp files and test $(PACKAGE_NAME))
	$(info   - make check    # Run lint and tests)
	$(info )
	$(info Cleaning)
	$(info ========)
	$(info   - make clean    # Clean compiled files)
	$(info )
	$(info Lint and tests require `cask`)
	$(info See https://github.com/$(REPO_USER)/$(REPO_NAME)#contribution)
	$(info )

##############################

%.elc: %.el
	$(EMACS) -Q --batch --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile $<

deps:
	EMACS="$(EMACS)" $(CASK) install

build: $(PACKAGE_NAME).elc

lint: deps
	EMACS="$(EMACS)" $(CASK) exec $(EMACS) -Q --batch -l package-lint -f package-lint-batch-and-exit $(PACKAGE_NAME).el
	$(EMACS) -Q --batch $(PACKAGE_NAME).el -f checkdoc-batch $(PACKAGE_NAME)-tests.el -f checkdoc-batch

test: build deps
	EMACS="$(EMACS)" $(CASK) exec $(EMACS) -Q --batch -L . -l $(PACKAGE_NAME)-tests.el -f cort-test-run

check: lint test

clean:
	rm -rf $(PACKAGE_NAME).elc .cask
