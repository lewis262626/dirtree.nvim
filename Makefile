NVIM ?= nvim

# Pinned so upstream changes (e.g. new icon glyphs) can't break screenshot tests.
MINI_REV := 074335cd1d1877d67b4458c3b6a149bb606bfe75
DEVICONS_REV := ff24e6b2dca4468aceb55418aa6938273dadb8eb

.PHONY: test deps clean

test: deps
	$(NVIM) --headless --noplugin -u scripts/minimal_init.lua -c "lua MiniTest.run()"

deps: deps/mini.nvim deps/nvim-web-devicons

deps/mini.nvim:
	git clone --filter=blob:none https://github.com/nvim-mini/mini.nvim $@
	git -C $@ checkout --quiet $(MINI_REV)

deps/nvim-web-devicons:
	git clone --filter=blob:none https://github.com/nvim-tree/nvim-web-devicons $@
	git -C $@ checkout --quiet $(DEVICONS_REV)

clean:
	rm -rf deps
