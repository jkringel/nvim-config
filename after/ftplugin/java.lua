-- guess-indent has nothing to detect in new/empty files, which then fall back to 8-wide hard tabs.
-- Default Java to 4 spaces to match spotless; guess-indent still overrides this on files it can read.
vim.bo.expandtab = true
vim.bo.shiftwidth = 4
vim.bo.tabstop = 4
vim.bo.softtabstop = 4
