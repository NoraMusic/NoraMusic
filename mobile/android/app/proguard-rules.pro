# jaudiotagger 的 StandardArtwork.getImage() 编译期引用桌面端 AWT/ImageIO，
# Android 运行时不存在这些类；标签写入走 AndroidArtwork，不会触达该路径。
-dontwarn java.awt.image.BufferedImage
-dontwarn javax.imageio.ImageIO
-dontwarn javax.imageio.stream.ImageInputStream
