PREFIX ?= $(HOME)/.local
BINDIR = $(DESTDIR)$(PREFIX)/bin

SCRIPTS = cstyle mpv-now playlist-sort screenshot ytloop.sh

all:

install:
	mkdir -p $(BINDIR)
	install -m 755 cstyle $(BINDIR)/cstyle
	install -m 644 cstyle.awk $(BINDIR)/cstyle.awk
	install -m 755 mpv-now $(BINDIR)/mpv-now
	install -m 755 playlist-sort $(BINDIR)/playlist-sort
	install -m 755 screenshot $(BINDIR)/screenshot
	install -m 755 ytloop.sh $(BINDIR)/ytloop.sh

uninstall:
	rm -f $(BINDIR)/cstyle $(BINDIR)/cstyle.awk $(BINDIR)/mpv-now $(BINDIR)/playlist-sort $(BINDIR)/screenshot $(BINDIR)/ytloop.sh

.PHONY: all install uninstall
