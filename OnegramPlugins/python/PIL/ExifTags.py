import enum


class Base(enum.IntEnum):
    ImageWidth = 0x0100
    ImageLength = 0x0101
    ImageDescription = 0x010E
    Make = 0x010F
    Model = 0x0110
    Orientation = 0x0112
    XResolution = 0x011A
    YResolution = 0x011B
    ResolutionUnit = 0x0128
    Software = 0x0131
    DateTime = 0x0132
    Artist = 0x013B
    HostComputer = 0x013C
    YCbCrPositioning = 0x0213
    Copyright = 0x8298
    ExposureTime = 0x829A
    FNumber = 0x829D
    ExifOffset = 0x8769
    ExposureProgram = 0x8822
    GPSInfo = 0x8825
    ISOSpeedRatings = 0x8827
    ExifVersion = 0x9000
    DateTimeOriginal = 0x9003
    DateTimeDigitized = 0x9004
    OffsetTime = 0x9010
    OffsetTimeOriginal = 0x9011
    OffsetTimeDigitized = 0x9012
    ComponentsConfiguration = 0x9101
    ShutterSpeedValue = 0x9201
    ApertureValue = 0x9202
    BrightnessValue = 0x9203
    ExposureBiasValue = 0x9204
    MaxApertureValue = 0x9205
    SubjectDistance = 0x9206
    MeteringMode = 0x9207
    LightSource = 0x9208
    Flash = 0x9209
    FocalLength = 0x920A
    MakerNote = 0x927C
    UserComment = 0x9286
    SubsecTime = 0x9290
    SubsecTimeOriginal = 0x9291
    SubsecTimeDigitized = 0x9292
    FlashPixVersion = 0xA000
    ColorSpace = 0xA001
    ExifImageWidth = 0xA002
    ExifImageHeight = 0xA003
    ExifInteroperabilityOffset = 0xA005
    SensingMethod = 0xA217
    SceneType = 0xA301
    CustomRendered = 0xA401
    ExposureMode = 0xA402
    WhiteBalance = 0xA403
    DigitalZoomRatio = 0xA404
    FocalLengthIn35mmFilm = 0xA405
    SceneCaptureType = 0xA406
    ImageUniqueID = 0xA420
    BodySerialNumber = 0xA431
    LensSpecification = 0xA432
    LensMake = 0xA433
    LensModel = 0xA434
    LensSerialNumber = 0xA435


class GPS(enum.IntEnum):
    GPSVersionID = 0x00
    GPSLatitudeRef = 0x01
    GPSLatitude = 0x02
    GPSLongitudeRef = 0x03
    GPSLongitude = 0x04
    GPSAltitudeRef = 0x05
    GPSAltitude = 0x06
    GPSTimeStamp = 0x07
    GPSSpeedRef = 0x0C
    GPSSpeed = 0x0D
    GPSImgDirectionRef = 0x10
    GPSImgDirection = 0x11
    GPSMapDatum = 0x12
    GPSDestBearingRef = 0x17
    GPSDestBearing = 0x18
    GPSProcessingMethod = 0x1B
    GPSDateStamp = 0x1D
    GPSHPositioningError = 0x1F


class IFD(enum.IntEnum):
    Exif = 0x8769
    GPSInfo = 0x8825
    Interop = 0xA005


TAGS = {item.value: item.name for item in Base}
GPSTAGS = {item.value: item.name for item in GPS}
