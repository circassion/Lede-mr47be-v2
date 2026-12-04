#
# Copyright (C) 2026
#
# This is free software, licensed under the Apache License, Version 2.0
#

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-vantage
PKG_VERSION:=1.2.2
PKG_RELEASE:=r1
PKG_MAINTAINER:=MR47BE
PKG_LICENSE:=Apache-2.0

include $(INCLUDE_DIR)/package.mk

# Prebuilt paket: derleme yok, dosyalar hazir.
define Build/Prepare
endef

define Build/Compile
endef

define Package/luci-theme-vantage
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=Themes
  TITLE:=Vantage Theme for LuCI
  DEPENDS:=+luci-base +luci-compat
  PKGARCH:=all
endef

define Package/luci-theme-vantage/description
  Vantage theme for the LuCI web interface.
endef

define Package/luci-theme-vantage/install
	$(INSTALL_DIR) $(1)/usr/share/luci
	$(INSTALL_DIR) $(1)/www
	$(CP) ./files/luci-theme-vantage/usr/. $(1)/usr/
	$(CP) ./files/luci-theme-vantage/www/. $(1)/www/
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(CP) ./files/luci-theme-vantage/etc/uci-defaults/30_luci-theme-vantage $(1)/etc/uci-defaults/
	$(INSTALL_DIR) $(1)/etc/config
	$(CP) ./files/luci-theme-vantage/etc/config/vantage_theme $(1)/etc/config/
endef

$(eval $(call BuildPackage,luci-theme-vantage))

define Package/luci-app-vantage
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=Collections
  TITLE:=Vantage Applications for LuCI
  DEPENDS:=+luci-base +luci-compat +rpcd +rpcd-mod-ucode
  PKGARCH:=all
endef

define Package/luci-app-vantage/description
  Vantage application collection for the LuCI web interface.
endef

define Package/luci-app-vantage/install
	$(INSTALL_DIR) $(1)/usr/share/luci
	$(INSTALL_DIR) $(1)/usr/libexec/rpcd
	$(INSTALL_DIR) $(1)/usr/share/rpcd
	$(INSTALL_DIR) $(1)/www
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_DIR) $(1)/etc/config
	$(CP) ./files/luci-app-vantage/usr/share/luci $(1)/usr/share/
	$(CP) ./files/luci-app-vantage/usr/libexec/rpcd $(1)/usr/libexec/
	$(CP) ./files/luci-app-vantage/usr/share/rpcd $(1)/usr/share/
	$(CP) ./files/luci-app-vantage/www/. $(1)/www/
	$(CP) ./files/luci-app-vantage/etc/uci-defaults/30_luci-app-vantage $(1)/etc/uci-defaults/
	$(CP) ./files/luci-app-vantage/etc/config/vantage $(1)/etc/config/
endef

$(eval $(call BuildPackage,luci-app-vantage))
