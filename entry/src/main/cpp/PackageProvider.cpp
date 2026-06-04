#include "RNOH/PackageProvider.h"

using namespace rnoh;

std::vector<std::shared_ptr<Package>> PackageProvider::getPackages() {
    // 当前不涉及三方库与自定义 TurboModule 或组件，返回空数组
    return {};
}