# Set 40GB GTT iVRAM on Fedora 45 (kernel uses std ttm and not amdtt)
#
# e.g. 40GB * 262144 = 10485760
#
#sudo grubby --update-kernel=ALL \
#  --remove-args="amdttm.pages_limit=10485760 amdttm.page_pool_size=10485760" \
#  --args="ttm.pages_limit=10485760 ttm.page_pool_size=10485760"
#
# after rebooting check with nvtop, radeontop or:
# cat /sys/module/ttm/parameters/pages_limit
#
#sudo grubby --update-kernel=ALL \
#  --args="ttm.pages_limit=10485760 ttm.page_pool_size=10485760"
#
# For 34GB
#sudo grubby --update-kernel=ALL \
#  --args="ttm.pages_limit=9437184 ttm.page_pool_size=9437184"
#
# For 44GB (recommended by Gemini since it is only a ceiling)
sudo grubby --update-kernel=ALL \
  --args="ttm.pages_limit=11534336 ttm.page_pool_size=11534336"
