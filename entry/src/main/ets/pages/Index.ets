import {
  ComponentBuilderContext,
  ResourceJSBundleProvider,
  RNApp,
  RNOHErrorDialog,
  RNOHLogger,
  TraceJSBundleProviderDecorator,
  RNOHCoreContext
} from '@rnoh/react-native-openharmony';
import { createRNPackages } from '../RNPackagesFactory';

@Builder
export function buildCustomRNComponent(ctx: ComponentBuilderContext) {}

const wrappedCustomRNComponentBuilder = wrapBuilder(buildCustomRNComponent)

@Entry
@Component
struct Index {
  @StorageLink('RNOHCoreContext') private rnohCoreContext: RNOHCoreContext | undefined = undefined
  @State shouldShow: boolean = false
  @State currentTab: number = 0
  @State enableBackgroundModeOnInvisible: boolean = true
  private logger!: RNOHLogger

  aboutToAppear() {
    this.logger = this.rnohCoreContext!.logger.clone("Index")
    const stopTracing = this.logger.clone("aboutToAppear").startTracing();

    this.shouldShow = true
    stopTracing();
  }

  onBackPress(): boolean | undefined {
    this.rnohCoreContext!.dispatchBackPress()
    return true
  }

  @Builder
  buildRNApp(appKey: string, enableBackgroundMode: boolean) {
    RNApp({
      rnInstanceConfig: {
        createRNPackages,
        enableNDKTextMeasuring: true,
        enableBackgroundExecutor: false,
        enableCAPIArchitecture: true,
        enableBackgroundModeOnInvisible: enableBackgroundMode,
        arkTsComponentNames: []
      },
      initialProps: { "foo": "bar" } as Record<string, string>,
      appKey: appKey,
      wrappedCustomRNComponentBuilder: wrappedCustomRNComponentBuilder,
      onSetUp: (rnInstance) => {
        rnInstance.enableFeatureFlag("ENABLE_RN_INSTANCE_CLEAN_UP")
      },
      jsBundleProvider: new TraceJSBundleProviderDecorator(
        new ResourceJSBundleProvider(this.rnohCoreContext!.uiAbilityContext.resourceManager, 'bundle.harmony.js'),
        this.rnohCoreContext!.logger),
    })
  }

  build() {
    Column() {
      if (this.rnohCoreContext && this.shouldShow) {
        if (this.rnohCoreContext?.isDebugModeEnabled) {
          RNOHErrorDialog({ ctx: this.rnohCoreContext })
        }
        Row() {
          Text('防空跑模式: ')
          Toggle({ type: ToggleType.Switch, isOn: this.enableBackgroundModeOnInvisible })
            .selectedColor('#007DFF')
            .onChange((isOn: boolean) => {
              this.enableBackgroundModeOnInvisible = isOn
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8 })
        .justifyContent(FlexAlign.End)

        Tabs({ index: this.currentTab, barPosition: BarPosition.End }) {
          TabContent() {
            this.buildRNApp("AwesomeProject_Home", false)
          }
          .tabBar('主页')

          TabContent() {
            this.buildRNApp("AwesomeProject_AntiIdle", this.enableBackgroundModeOnInvisible)
          }
          .tabBar('防空跑')
        }
        .onChange((index: number) => {
          this.currentTab = index
        })
        .height('100%')
        .width('100%')
      }
    }
    .height('100%')
    .width('100%')
  }
}
