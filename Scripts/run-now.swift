import Foundation
DistributedNotificationCenter.default().postNotificationName(.init("io.github.franzenzenhofer.speedwidget.runNow"), object: nil, userInfo: nil, deliverImmediately: true)
print("run-now sent")
