LOCAL_PATH := device/huawei/dby_w09
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/prebuilt/Image.gz:$(TARGET_COPY_OUT_RECOVERY)/root/Image.gz

# Shared libs needed by stock QTI qseecomd / keymaster@4.0 / libdrmfs / libspcom
PRODUCT_PACKAGES += \
    libion \
    libxml2
