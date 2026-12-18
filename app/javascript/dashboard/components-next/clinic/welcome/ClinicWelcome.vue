<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { useClinicWelcome } from 'dashboard/composables/useClinicWelcome';
import { GUIDED_SLIDE } from 'dashboard/helper/clinicWelcome';
import Button from 'dashboard/components-next/button/Button.vue';
import WelcomeIllustration from './WelcomeIllustration.vue';

// The clinic welcome (the Dashboard's `/bem-vindo`): a cover and 6 slides, plus the guided setup
// slide while the readiness is below 100%. A full-screen overlay over the app, mounted in App.vue,
// shown on the first access of administrators and managers of migrated accounts.
const { t } = useI18n();
const globalConfig = useMapGetter('globalConfig/get');
const { isVisible, slides, finish, startGuidedSetup } = useClinicWelcome();

const step = ref(-1); // -1 = cover

const slideKey = computed(() => slides.value[step.value]);
const isLast = computed(() => step.value === slides.value.length - 1);
const hasGuided = computed(() => slides.value.includes(GUIDED_SLIDE));
const slideText = key => t(`CLINIC_WELCOME.SLIDES.${slideKey.value}.${key}`);
</script>

<template>
  <div
    v-if="isVisible"
    class="fixed inset-0 z-50 overflow-hidden bg-[#eef0f3] dark:bg-n-background"
    role="main"
    aria-labelledby="clinic-welcome-title"
  >
    <div
      class="absolute pointer-events-none -right-[6%] -top-[30%] w-[44%] h-[160%] blur-[26px] opacity-90 dark:opacity-50 bg-[radial-gradient(circle_at_58%_46%,#16243e_0%,#274a86_14%,#3e72c4_28%,#7ba3d6_44%,#bfd4ef_60%,rgba(238,240,243,0)_80%)]"
    />
    <div class="absolute inset-0 overflow-y-auto">
      <div class="grid min-h-full px-3 pt-16 pb-4 place-items-center sm:p-6">
        <div
          class="w-full max-w-[57.5rem] overflow-hidden shadow-xl rounded-2xl outline outline-1 outline-n-weak bg-n-solid-1"
        >
          <section
            v-if="step === -1"
            class="grid px-5 text-center justify-items-center py-9 sm:px-12 sm:py-14"
          >
            <img
              :src="globalConfig.logo"
              :alt="globalConfig.installationName"
              class="w-auto h-10 mb-6 sm:mb-8 sm:h-[52px] dark:hidden"
            />
            <img
              :src="globalConfig.logoDark"
              :alt="globalConfig.installationName"
              class="hidden w-auto h-10 mb-6 sm:mb-8 sm:h-[52px] dark:block"
            />
            <h1
              id="clinic-welcome-title"
              class="mb-3.5 text-[26px] font-bold leading-tight sm:text-4xl text-n-slate-12"
            >
              {{ t('CLINIC_WELCOME.COVER.TITLE_1') }}
              <br />
              {{ t('CLINIC_WELCOME.COVER.TITLE_2') }}
            </h1>
            <p
              class="mb-3 max-w-[56ch] text-[15px] sm:text-base text-n-slate-11"
            >
              {{ t('CLINIC_WELCOME.COVER.P1') }}
            </p>
            <p class="max-w-[56ch] text-[15px] sm:text-base text-n-slate-11">
              {{ t('CLINIC_WELCOME.COVER.P2') }}
            </p>
            <Button
              :label="t('CLINIC_WELCOME.COVER.START')"
              size="lg"
              class="justify-center w-full mt-6 sm:w-auto sm:px-10"
              @click="step = 0"
            />
          </section>

          <template v-else>
            <div
              class="flex items-center justify-between px-4 py-2.5 border-b border-n-weak sm:px-5"
            >
              <span>
                <img
                  :src="globalConfig.logo"
                  :alt="globalConfig.installationName"
                  class="w-auto h-[26px] sm:h-[30px] dark:hidden"
                />
                <img
                  :src="globalConfig.logoDark"
                  :alt="globalConfig.installationName"
                  class="hidden w-auto h-[26px] sm:h-[30px] dark:block"
                />
              </span>
              <Button
                :label="t('CLINIC_WELCOME.SKIP')"
                variant="ghost"
                color="slate"
                size="sm"
                @click="finish()"
              />
            </div>
            <div
              class="grid min-h-[330px] px-2 py-4 overflow-hidden border-b place-items-center border-n-weak bg-n-solid-2 sm:p-5"
            >
              <div class="w-full">
                <WelcomeIllustration :kind="slideKey" />
              </div>
            </div>
            <div class="px-[18px] pt-4 pb-1 sm:px-7 sm:pt-5">
              <h2
                id="clinic-welcome-title"
                class="mb-1.5 text-lg font-bold sm:text-xl text-n-slate-12"
              >
                {{ slideText('TITLE') }}
              </h2>
              <div class="max-w-[72ch] space-y-2 text-n-slate-11">
                <p>{{ slideText('P1') }}</p>
                <p>{{ slideText('P2') }}</p>
              </div>
            </div>
            <div
              class="flex flex-col-reverse gap-3 px-[18px] pt-3 pb-[18px] sm:flex-row sm:items-center sm:justify-between sm:px-5"
            >
              <div class="flex justify-center gap-1.5" aria-hidden="true">
                <span
                  v-for="(key, index) in slides"
                  :key="key"
                  class="h-2 transition-all rounded-full"
                  :class="
                    index === step ? 'w-[22px] bg-n-brand' : 'w-2 bg-n-slate-6'
                  "
                />
              </div>
              <div class="flex flex-wrap gap-2">
                <Button
                  :label="t('CLINIC_WELCOME.BACK')"
                  variant="outline"
                  color="slate"
                  class="justify-center flex-1 sm:flex-none"
                  @click="step -= 1"
                />
                <template v-if="isLast && hasGuided">
                  <Button
                    :label="t('CLINIC_WELCOME.OPEN_PANEL')"
                    variant="outline"
                    color="slate"
                    class="justify-center flex-1 sm:flex-none"
                    @click="finish()"
                  />
                  <Button
                    :label="t('CLINIC_WELCOME.START_GUIDED')"
                    class="justify-center order-first basis-full sm:order-none sm:basis-auto"
                    @click="startGuidedSetup"
                  />
                </template>
                <Button
                  v-else-if="isLast"
                  :label="t('CLINIC_WELCOME.FINISH')"
                  class="justify-center flex-1 sm:flex-none"
                  @click="finish()"
                />
                <Button
                  v-else
                  :label="t('CLINIC_WELCOME.NEXT')"
                  class="justify-center flex-1 sm:flex-none"
                  @click="step += 1"
                />
              </div>
            </div>
          </template>
        </div>
      </div>
    </div>
  </div>
</template>
