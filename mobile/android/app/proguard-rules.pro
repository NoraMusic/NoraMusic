# jaudiotagger 的 StandardArtwork.getImage() 编译期引用桌面端 AWT/ImageIO，
# Android 运行时不存在这些类；标签写入走 AndroidArtwork，不会触达该路径。
-dontwarn java.awt.image.BufferedImage
-dontwarn java.awt.Graphics2D
-dontwarn java.awt.Image
-dontwarn java.awt.geom.AffineTransform
-dontwarn java.awt.image.ImageObserver
-dontwarn java.awt.image.RenderedImage
-dontwarn javax.imageio.ImageIO
-dontwarn javax.imageio.ImageWriter
-dontwarn javax.imageio.stream.ImageInputStream
-dontwarn javax.imageio.stream.ImageOutputStream
-dontwarn javax.swing.filechooser.FileFilter

# Jaudiotagger copies ID3 frame bodies through reflection. R8 was removing
# and renaming the copy constructors in Release, which caused errors such as
# "NoSuchMethodException: Error finding constructor to create copy:qz".
# Keep the library's classes and constructors intact for both tag parsing and
# tag writing on Android.
-keep class org.jaudiotagger.** { *; }
