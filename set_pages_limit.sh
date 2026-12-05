# Set 40GB GTT iVRAM on Fedora 45
sudo grubby --update-kernel=ALL \
  --args="ttm.pages_limit=10485760 ttm.page_pool_size=10485760"
