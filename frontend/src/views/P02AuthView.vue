<template>
  <div class="auth-shell">
    <div class="auth-brand-panel">
      <div class="brand-top" @click="router.push('/p-01')">
        <span class="b-mark">析</span>
        <div>
          <strong>智析财务 AI</strong>
          <span>FIN-AGENT INTELLIGENCE</span>
        </div>
      </div>

      <div class="brand-main">
        <h1>面向多上市公司的<br />AI 智能体财务分析平台</h1>
        <p>实时纳管多家 A 股上市公司公开披露的年报与季报数据，通过多智能体协同完成三大报表勾稽、跨公司指标对比、风险归因、自然语言问答与合规报告生成。</p>
        <div class="feature-list">
          <div class="f-item"><strong>多公司总览与横向对标</strong><span>覆盖宁德时代、比亚迪、贵州茅台、美的集团、隆基绿能等 A 股龙头</span></div>
          <div class="f-item"><strong>CR-01 多版本口径</strong><span>公开财报溯源留痕，人工复核勾稽后唯一生效</span></div>
          <div class="f-item"><strong>RBAC 五角色隔离与降级</strong><span>严格权限管控，回答附带财报引用，支持离线规则引擎降级</span></div>
        </div>
      </div>

      <div class="brand-foot">多上市公司公开财报数据源 · AI 辅助分析解读，不构成投资建议</div>
    </div>

    <div class="auth-form-panel">
      <div class="form-card">
        <div class="form-top-bar">
          <el-button link type="info" @click="router.push('/p-01')">← 返回门户首页</el-button>
          <span class="mono-chip">P-02</span>
        </div>

        <el-tabs v-model="activeTab" class="auth-tabs">
          <el-tab-pane label="账号登录" name="login">
            <el-form label-position="top" @submit.prevent="handleLogin">
              <el-form-item label="工号或邮箱" required>
                <el-input v-model="loginForm.username" size="large" placeholder="请输入账号，如 analyst01" />
              </el-form-item>
              <el-form-item label="登录密码" required>
                <el-input v-model="loginForm.password" size="large" type="password" show-password placeholder="请输入密码" />
              </el-form-item>
              <el-form-item label="验证码" required>
                <div style="display: flex; gap: 10px; width: 100%">
                  <el-input v-model="loginForm.captcha_code" size="large" placeholder="验证码" style="flex: 1" />
                  <span class="captcha-plate" @click="refreshCaptcha" title="点击刷新">{{ captchaPreview }}</span>
                </div>
              </el-form-item>

              <el-button type="primary" size="large" style="width: 100%; margin-top: 4px" :loading="submitting" native-type="submit">
                登录工作台
              </el-button>
            </el-form>

            <div class="demo-picker">
              <div class="demo-title">
                <span>快捷填入演示角色（统一密码 Demo2026）</span>
                <el-button link type="primary" size="small" @click="resetDialog = true">忘记密码？</el-button>
              </div>
              <div class="role-pills">
                <button
                  v-for="acc in demoAccounts"
                  :key="acc.u"
                  type="button"
                  class="role-pill"
                  :class="{ selected: loginForm.username === acc.u }"
                  @click="fillDemo(acc.u)"
                >
                  <strong>{{ acc.role }}</strong>
                  <span>{{ acc.u }}</span>
                </button>
              </div>
            </div>
          </el-tab-pane>

          <el-tab-pane label="新用户注册" name="register">
            <el-form label-position="top" @submit.prevent="handleRegister">
              <el-form-item label="工号 / 用户名" required>
                <el-input v-model="regForm.username" size="large" placeholder="全局唯一，如 analyst02" />
              </el-form-item>
              <el-form-item label="邮箱（可选）">
                <el-input v-model="regForm.email" size="large" placeholder="analyst02@finagent.cn" />
              </el-form-item>
              <el-form-item label="设置密码（8～20位，含字母与数字）" required>
                <el-input v-model="regForm.password" size="large" type="password" show-password />
              </el-form-item>
              <el-form-item label="确认密码" required>
                <el-input v-model="regForm.confirm_password" size="large" type="password" show-password />
              </el-form-item>
              <el-form-item label="验证码" required>
                <div style="display: flex; gap: 10px; width: 100%">
                  <el-input v-model="regForm.captcha_code" size="large" style="flex: 1" />
                  <span class="captcha-plate" @click="refreshCaptcha">{{ captchaPreview }}</span>
                </div>
              </el-form-item>
              <el-button type="primary" size="large" style="width: 100%" :loading="regSubmitting" native-type="submit">
                注册账号（默认分析师角色）
              </el-button>
            </el-form>
          </el-tab-pane>
        </el-tabs>

        <div class="security-tip">
          安全说明：密码经 BCrypt 加密存储；连续 5 次密码错误将锁定 15 分钟。
        </div>
      </div>
    </div>

    <el-dialog v-model="resetDialog" title="找回密码" width="420px">
      <el-form label-position="top">
        <el-form-item label="注册邮箱" required>
          <el-input v-model="resetEmail" placeholder="请输入注册邮箱" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="resetDialog = false">取消</el-button>
        <el-button type="primary" @click="handleReset">模拟发送重置提示</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { ElMessage } from 'element-plus';
import http, { unwrap } from '@/api/http';
import { useAuthStore, type UserProfile } from '@/stores/auth';

const route = useRoute();
const router = useRouter();
const auth = useAuthStore();

const activeTab = ref('login');
const captchaId = ref('demo');
const captchaPreview = ref('1024');
const submitting = ref(false);
const regSubmitting = ref(false);
const resetDialog = ref(false);
const resetEmail = ref('');

const demoAccounts = [
  { role: '分析师', u: 'analyst01' },
  { role: 'CFO', u: 'cfo01' },
  { role: '董秘/IR', u: 'ir01' },
  { role: '审计员', u: 'audit01' },
  { role: '管理员', u: 'admin01' },
];

const loginForm = reactive({ username: 'analyst01', password: '', captcha_code: '1024' });
const regForm = reactive({ username: '', email: '', password: '', confirm_password: '', captcha_code: '1024' });

async function refreshCaptcha() {
  try {
    const res = await unwrap<{ captcha_id: string; code_preview: string }>(http.get('/auth/captcha'));
    captchaId.value = res.captcha_id;
    captchaPreview.value = res.code_preview;
    loginForm.captcha_code = res.code_preview;
    regForm.captcha_code = res.code_preview;
  } catch {
    captchaId.value = 'demo';
    captchaPreview.value = '1024';
  }
}

function fillDemo(username: string) {
  loginForm.username = username;
  loginForm.password = 'Demo2026';
  loginForm.captcha_code = captchaPreview.value;
}

async function handleLogin() {
  if (!loginForm.username.trim() || !loginForm.password) {
    ElMessage.warning('请输入工号和密码');
    return;
  }
  submitting.value = true;
  try {
    const res = await unwrap<{ access_token: string; user: UserProfile }>(
      http.post('/auth/login', {
        username: loginForm.username.trim(),
        password: loginForm.password,
        captcha_id: captchaId.value,
        captcha_code: loginForm.captcha_code.trim(),
      })
    );
    auth.setSession(res.access_token, res.user);
    ElMessage.success(`欢迎回来，${res.user.real_name}（${res.user.role_name}）`);
    const redirect = typeof route.query.redirect === 'string' ? route.query.redirect : '/p-14';
    router.push(redirect);
  } catch {
    await refreshCaptcha();
  } finally {
    submitting.value = false;
  }
}

async function handleRegister() {
  if (!regForm.username.trim() || !regForm.password) {
    ElMessage.warning('请填写注册工号和密码');
    return;
  }
  regSubmitting.value = true;
  try {
    await unwrap(
      http.post('/auth/register', {
        username: regForm.username.trim(),
        email: regForm.email.trim() || undefined,
        password: regForm.password,
        confirm_password: regForm.confirm_password,
        captcha_id: captchaId.value,
        captcha_code: regForm.captcha_code.trim(),
      })
    );
    ElMessage.success('注册成功，请登录');
    loginForm.username = regForm.username.trim();
    loginForm.password = '';
    activeTab.value = 'login';
    await refreshCaptcha();
  } catch {
    await refreshCaptcha();
  } finally {
    regSubmitting.value = false;
  }
}

async function handleReset() {
  if (!resetEmail.value.includes('@')) {
    ElMessage.warning('请输入有效邮箱地址');
    return;
  }
  const res = await unwrap<{ note: string }>(http.post('/auth/reset-password', { email: resetEmail.value.trim() }));
  ElMessage.success(res.note || '演示找回提示已发送');
  resetDialog.value = false;
}

onMounted(refreshCaptcha);
</script>

<style scoped>
.auth-shell {
  min-height: 100vh;
  display: grid;
  grid-template-columns: 1.05fr 1fr;
  background: var(--bg);
}
.auth-brand-panel {
  background: linear-gradient(155deg, #091930 0%, #14325C 55%, #1D4E89 100%);
  color: #FFFFFF;
  padding: 40px 48px;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
}
.brand-top {
  display: flex;
  align-items: center;
  gap: 12px;
  cursor: pointer;
}
.b-mark {
  width: 40px;
  height: 40px;
  border-radius: 10px;
  background: linear-gradient(135deg, #3B82F6, #1D4ED8);
  display: grid;
  place-items: center;
  font-size: 20px;
  font-weight: 700;
}
.brand-top strong {
  display: block;
  font-size: 18px;
}
.brand-top span {
  font-size: 10px;
  letter-spacing: 1.4px;
  color: #93C5FD;
}
.brand-main h1 {
  font-size: 30px;
  line-height: 1.3;
  margin: 0 0 14px;
}
.brand-main p {
  color: #CBD5E1;
  font-size: 14.5px;
  max-width: 480px;
  margin: 0 0 28px;
}
.feature-list {
  display: flex;
  flex-direction: column;
  gap: 14px;
}
.f-item {
  background: rgba(255, 255, 255, 0.08);
  border: 1px solid rgba(255, 255, 255, 0.12);
  border-radius: 10px;
  padding: 12px 16px;
}
.f-item strong {
  display: block;
  font-size: 14px;
  margin-bottom: 2px;
}
.f-item span {
  font-size: 12.5px;
  color: #CBD5E1;
}
.brand-foot {
  font-size: 12px;
  color: #94A3B8;
}
.auth-form-panel {
  display: grid;
  place-items: center;
  padding: 32px 24px;
}
.form-card {
  width: 100%;
  max-width: 440px;
  background: #FFFFFF;
  border: 1px solid var(--line);
  border-radius: 14px;
  padding: 26px 30px;
  box-shadow: 0 10px 30px rgba(15, 23, 42, 0.06);
}
.form-top-bar {
  display: flex;
  justify-content: space-between;
  align-items: center;
  margin-bottom: 10px;
}
.captcha-plate {
  display: grid;
  place-items: center;
  min-width: 96px;
  background: var(--navy-deep);
  color: #fff;
  font: 700 17px/1 ui-monospace, Consolas, monospace;
  letter-spacing: 4px;
  border-radius: 8px;
  cursor: pointer;
  user-select: none;
}
.demo-picker {
  margin-top: 20px;
  padding-top: 16px;
  border-top: 1px solid var(--line-soft);
}
.demo-title {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-size: 12px;
  color: var(--muted);
  margin-bottom: 10px;
}
.role-pills {
  display: grid;
  grid-template-columns: repeat(5, minmax(0, 1fr));
  gap: 6px;
}
.role-pill {
  border: 1px solid var(--line);
  background: #F8FAFC;
  border-radius: 8px;
  padding: 7px 4px;
  cursor: pointer;
  text-align: center;
  transition: all 0.15s;
}
.role-pill:hover,
.role-pill.selected {
  border-color: var(--accent);
  background: var(--accent-soft);
}
.role-pill strong {
  display: block;
  font-size: 12px;
  color: var(--ink);
}
.role-pill span {
  display: block;
  font-size: 10.5px;
  color: var(--muted);
  font-family: ui-monospace, Consolas, monospace;
}
.security-tip {
  margin-top: 16px;
  font-size: 12px;
  color: var(--muted);
  text-align: center;
}
@media (max-width: 960px) {
  .auth-shell {
    grid-template-columns: 1fr;
  }
  .auth-brand-panel {
    display: none;
  }
}
</style>
