$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base.mk)
$(call inherit-product, vendor/twrp/config/common.mk)
$(call inherit-product, device/huawei/dby_w09/device.mk)

PRODUCT_DEVICE := dby_w09
PRODUCT_NAME := twrp_dby_w09
PRODUCT_BRAND := Huawei
PRODUCT_MODEL := DBY-W09
PRODUCT_MANUFACTURER := HUAWEI
