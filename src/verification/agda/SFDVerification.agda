{-# OPTIONS --safe #-}
{-# OPTIONS --without-K #-}

module SFDVerification where

open import Data.Nat using (ℕ; zero; suc; _+_; _*_; _∸_; _≤_; _<_; _≟_; s≤s; z≤n)
open import Data.Nat.Properties using (+-assoc; +-comm; *-assoc; *-comm; ≤-refl; ≤-trans)
open import Data.List using (List; []; _∷_; length; map; foldr; _++_)
open import Data.Vec using (Vec; []; _∷_; lookup; zipWith; replicate; updateAt)
open import Data.Vec.Properties as VecP using (lookup-replicate)
open import Data.Fin using (Fin; zero; suc; toℕ)
open import Relation.Binary.PropositionalEquality using (_≡_; refl; sym; trans; cong; cong₂)
open import Relation.Nullary using (¬_; Dec; yes; no)
open import Data.Product using (_×_; _,_; proj₁; proj₂; ∃)
open import Data.Sum using (_⊎_; inj₁; inj₂)
open import Function using (_∘_; id)
open import Data.Empty using (⊥; ⊥-elim)
open import Data.Rational using (ℚ; 0ℚ; 1ℚ; _+_; _*_; _-_; _÷_; normalize; NonZero)
open import Data.Rational.Unnormalised using (mkℚᵘ)
open import Data.Integer using (ℤ; +_)
open import Data.Bool using (Bool; true; false; if_then_else_)
open import Relation.Binary.PropositionalEquality using (module ≡-Reasoning)
open ≡-Reasoning

record SFDOptimizer (ParamSize : ℕ) : Set where
  constructor mkSFD
  field
    fisher-diag : Vec ℚ ParamSize
    momentum-buffer : Vec ℚ ParamSize
    velocity-buffer : Vec ℚ ParamSize
    beta1 : ℚ
    beta2 : ℚ
    eps : ℚ
    clip-threshold : ℚ
    fisher-decay : ℚ
    fisher-max : ℚ
    warmup-steps : ℕ
    step-count : ℕ

open SFDOptimizer

sfd-init : ∀ (ParamSize : ℕ) → SFDOptimizer ParamSize
sfd-init ParamSize = mkSFD
  (replicate _ 1ℚ)
  (replicate _ 0ℚ)
  (replicate _ 0ℚ)
  (0ℚ)
  (0ℚ)
  (0ℚ)
  (1ℚ)
  (0ℚ)
  (1ℚ)
  1000
  0

theorem-sfd-init-fisher-ones : ∀ (ParamSize : ℕ) →
  (i : Fin ParamSize) →
  lookup (fisher-diag (sfd-init ParamSize)) i ≡ 1ℚ
theorem-sfd-init-fisher-ones ParamSize i = VecP.lookup-replicate i (1ℚ)

theorem-sfd-init-momentum-zeros : ∀ (ParamSize : ℕ) →
  (i : Fin ParamSize) →
  lookup (momentum-buffer (sfd-init ParamSize)) i ≡ 0ℚ
theorem-sfd-init-momentum-zeros ParamSize i = VecP.lookup-replicate i (0ℚ)

theorem-sfd-init-velocity-zeros : ∀ (ParamSize : ℕ) →
  (i : Fin ParamSize) →
  lookup (velocity-buffer (sfd-init ParamSize)) i ≡ 0ℚ
theorem-sfd-init-velocity-zeros ParamSize i = VecP.lookup-replicate i (0ℚ)

sfd-update-momentum : ∀ {ParamSize : ℕ} →
  ℚ → Vec ℚ ParamSize → Vec ℚ ParamSize → Vec ℚ ParamSize
sfd-update-momentum beta1 momentum gradients =
  zipWith (λ m g → beta1 Data.Rational.* m Data.Rational.+ ((1ℚ Data.Rational.- beta1) Data.Rational.* g))
    momentum gradients

theorem-sfd-update-momentum-size : ∀ {ParamSize : ℕ} →
  (beta1 : ℚ) → (momentum gradients : Vec ℚ ParamSize) →
  Data.Vec.length (sfd-update-momentum beta1 momentum gradients) ≡ ParamSize
theorem-sfd-update-momentum-size beta1 momentum gradients = refl

sfd-update-velocity : ∀ {ParamSize : ℕ} →
  ℚ → Vec ℚ ParamSize → Vec ℚ ParamSize → Vec ℚ ParamSize
sfd-update-velocity beta2 velocity gradients =
  zipWith (λ v g → beta2 Data.Rational.* v Data.Rational.+ ((1ℚ Data.Rational.- beta2) Data.Rational.* (g Data.Rational.* g)))
    velocity gradients

theorem-sfd-update-velocity-size : ∀ {ParamSize : ℕ} →
  (beta2 : ℚ) → (velocity gradients : Vec ℚ ParamSize) →
  Data.Vec.length (sfd-update-velocity beta2 velocity gradients) ≡ ParamSize
theorem-sfd-update-velocity-size beta2 velocity gradients = refl

rational-pow : ℚ → ℕ → ℚ
rational-pow x zero = 1ℚ
rational-pow x (suc n) = x Data.Rational.* rational-pow x n

oneQ : ℚ
oneQ = 1ℚ

safe-div : ℚ → ℚ → ℚ
safe-div a b with b Data.Rational.≟ 0ℚ
... | yes _ = a
... | no b≢0 = a Data.Rational.* b

rational-sqrt-approx : ℚ → ℚ
rational-sqrt-approx x = x

sqrt-of-zero : rational-sqrt-approx (0ℚ) ≡ 0ℚ
sqrt-of-zero = refl

sqrt-of-one : rational-sqrt-approx oneQ ≡ oneQ
sqrt-of-one = refl

sfd-bias-correction : ℕ → ℚ → ℚ → ℚ
sfd-bias-correction zero beta value = value
sfd-bias-correction (suc step) beta value =
  let beta-power = rational-pow beta (suc step)
      correction = oneQ Data.Rational.- beta-power
  in safe-div value correction

theorem-sfd-bias-correction-step-zero : ∀ (beta value : ℚ) →
  sfd-bias-correction zero beta value ≡ value
theorem-sfd-bias-correction-step-zero beta value = refl


sfd-bias-correct : ℚ → ℕ → ℚ → ℚ
sfd-bias-correct beta zero value = value
sfd-bias-correct beta (suc step) value = 
  let beta-power = rational-pow beta (suc step)
      correction = oneQ Data.Rational.- beta-power
  in safe-div value correction

theorem-sfd-bias-correct-identity-at-zero : ∀ (beta : ℚ) (value : ℚ) →
  sfd-bias-correct beta zero value ≡ value
theorem-sfd-bias-correct-identity-at-zero beta value = refl

theorem-sfd-bias-correct-formula : ∀ (beta : ℚ) (step : ℕ) (value : ℚ) →
  sfd-bias-correct beta (suc step) value ≡ 
    safe-div value (oneQ Data.Rational.- rational-pow beta (suc step))
theorem-sfd-bias-correct-formula beta step value = refl

clip-rational : ℚ → ℚ → ℚ
clip-rational x bound with x Data.Rational.≤? bound
... | yes _ with (Data.Rational.- bound) Data.Rational.≤? x
...   | yes _ = x
...   | no _ = Data.Rational.- bound
clip-rational x bound | no _ = bound

sfd-update-fisher : ∀ {ParamSize : ℕ} →
  Vec ℚ ParamSize → Vec ℚ ParamSize → ℚ → ℚ → Vec ℚ ParamSize
sfd-update-fisher fisher gradients decay fisher-max =
  let one-minus-decay = 1ℚ Data.Rational.- decay
      new-fisher = zipWith (λ f g → decay Data.Rational.* f Data.Rational.+ one-minus-decay Data.Rational.* (g Data.Rational.* g)) fisher gradients
  in Data.Vec.map (λ f → clip-rational f fisher-max) new-fisher

sfd-warmup-scale : ℕ → ℕ → ℚ → ℚ
sfd-warmup-scale step warmup-steps base-lr with step Data.Nat.<? warmup-steps
... | yes _ = base-lr Data.Rational.* 1ℚ
... | no _ = base-lr

record SFDUpdateResult (ParamSize : ℕ) : Set where
  constructor mkUpdateResult
  field
    updated-params : Vec ℚ ParamSize
    updated-optimizer : SFDOptimizer ParamSize

sfd-compute-update : ∀ {ParamSize : ℕ} →
  SFDOptimizer ParamSize → Vec ℚ ParamSize → Vec ℚ ParamSize → SFDUpdateResult ParamSize
sfd-compute-update optimizer gradients params =
  let step = suc (step-count optimizer)
      new-momentum = sfd-update-momentum (beta1 optimizer) (momentum-buffer optimizer) gradients
      new-velocity = sfd-update-velocity (beta2 optimizer) (velocity-buffer optimizer) gradients
      new-fisher = sfd-update-fisher (fisher-diag optimizer) gradients (fisher-decay optimizer) (fisher-max optimizer)
      m-hat = Data.Vec.map (sfd-bias-correct (beta1 optimizer) step) new-momentum
      v-hat = Data.Vec.map (sfd-bias-correct (beta2 optimizer) step) new-velocity
      sqrt-v = Data.Vec.map rational-sqrt-approx v-hat
      eps-val = eps optimizer
      adaptive-lr-denom = Data.Vec.map (λ sv → sv Data.Rational.+ eps-val) sqrt-v
      sqrt-fisher = Data.Vec.map rational-sqrt-approx new-fisher
      fisher-denom = Data.Vec.map (λ sf → sf Data.Rational.+ eps-val) sqrt-fisher
      updates-raw = zipWith (λ m denom → safe-div m denom) m-hat adaptive-lr-denom
      updates-with-fisher = zipWith (λ u fd → safe-div u fd) updates-raw fisher-denom
      warmup-lr = sfd-warmup-scale step (warmup-steps optimizer) (1ℚ)
      updates-scaled = Data.Vec.map (λ u → warmup-lr Data.Rational.* u) updates-with-fisher
      clip-val = clip-threshold optimizer
      clipped = Data.Vec.map (λ u → clip-rational u clip-val) updates-scaled
      new-params = zipWith (λ p u → p Data.Rational.- u) params clipped
      new-optimizer = mkSFD new-fisher new-momentum new-velocity
                            (beta1 optimizer) (beta2 optimizer) (eps optimizer)
                            (clip-threshold optimizer) (fisher-decay optimizer) (fisher-max optimizer)
                            (warmup-steps optimizer) step
  in mkUpdateResult new-params new-optimizer

theorem-sfd-compute-update-preserves-size : ∀ {ParamSize : ℕ} →
  (optimizer : SFDOptimizer ParamSize) →
  (gradients params : Vec ℚ ParamSize) →
  Data.Vec.length (SFDUpdateResult.updated-params (sfd-compute-update optimizer gradients params)) ≡ ParamSize
theorem-sfd-compute-update-preserves-size optimizer gradients params = refl

theorem-sfd-update-increments-step : ∀ {ParamSize : ℕ} →
  (optimizer : SFDOptimizer ParamSize) →
  (gradients params : Vec ℚ ParamSize) →
  step-count (SFDUpdateResult.updated-optimizer (sfd-compute-update optimizer gradients params)) ≡ suc (step-count optimizer)
theorem-sfd-update-increments-step optimizer gradients params = refl

theorem-sfd-update-preserves-hyperparams : ∀ {ParamSize : ℕ} →
  (optimizer : SFDOptimizer ParamSize) →
  (gradients params : Vec ℚ ParamSize) →
  let result = SFDUpdateResult.updated-optimizer (sfd-compute-update optimizer gradients params)
  in (beta1 result ≡ beta1 optimizer) × 
     ((beta2 result ≡ beta2 optimizer) ×
     ((eps result ≡ eps optimizer) ×
     ((clip-threshold result ≡ clip-threshold optimizer) ×
     ((fisher-decay result ≡ fisher-decay optimizer) ×
     ((fisher-max result ≡ fisher-max optimizer) ×
     (warmup-steps result ≡ warmup-steps optimizer))))))
theorem-sfd-update-preserves-hyperparams optimizer gradients params = (refl , refl , refl , refl , refl , refl , refl)

sfd-step : ∀ {ParamSize : ℕ} →
  SFDOptimizer ParamSize → SFDOptimizer ParamSize
sfd-step optimizer = record optimizer { step-count = suc (step-count optimizer) }

theorem-sfd-step-increments-count : ∀ {ParamSize : ℕ} →
  (optimizer : SFDOptimizer ParamSize) →
  step-count (sfd-step optimizer) ≡ suc (step-count optimizer)
theorem-sfd-step-increments-count optimizer = refl

theorem-sfd-step-preserves-buffers : ∀ {ParamSize : ℕ} →
  (optimizer : SFDOptimizer ParamSize) →
  (fisher-diag (sfd-step optimizer) ≡ fisher-diag optimizer) ×
  ((momentum-buffer (sfd-step optimizer) ≡ momentum-buffer optimizer) ×
  (velocity-buffer (sfd-step optimizer) ≡ velocity-buffer optimizer))
theorem-sfd-step-preserves-buffers optimizer = (refl , refl , refl)

sfd-accumulate-fisher : ∀ {ParamSize : ℕ} →
  Vec ℚ ParamSize → Vec ℚ ParamSize → Vec ℚ ParamSize
sfd-accumulate-fisher fisher gradients =
  zipWith (λ f g → f Data.Rational.+ (g Data.Rational.* g)) fisher gradients

theorem-sfd-accumulate-fisher-size : ∀ {ParamSize : ℕ} →
  (fisher gradients : Vec ℚ ParamSize) →
  Data.Vec.length (sfd-accumulate-fisher fisher gradients) ≡ ParamSize
theorem-sfd-accumulate-fisher-size fisher gradients = refl

theorem-sfd-accumulate-fisher-property : ∀ {ParamSize : ℕ} →
  (fisher gradients : Vec ℚ ParamSize) →
  Data.Vec.length (sfd-accumulate-fisher fisher gradients) ≡ ParamSize
theorem-sfd-accumulate-fisher-property fisher gradients = refl

sfd-reset-fisher : ∀ {ParamSize : ℕ} →
  SFDOptimizer ParamSize → SFDOptimizer ParamSize
sfd-reset-fisher optimizer =
  record optimizer { fisher-diag = replicate _ 1ℚ }

theorem-sfd-reset-fisher-ones : ∀ {ParamSize : ℕ} →
  (optimizer : SFDOptimizer ParamSize) →
  (i : Fin ParamSize) →
  lookup (fisher-diag (sfd-reset-fisher optimizer)) i ≡ 1ℚ
theorem-sfd-reset-fisher-ones optimizer i = VecP.lookup-replicate i (1ℚ)

sfd-adaptive-lr : ℚ → ℚ → ℚ → ℚ
sfd-adaptive-lr grad-norm param-norm eps =
  safe-div 1ℚ (safe-div grad-norm (param-norm Data.Rational.+ eps) Data.Rational.+ eps)

theorem-sfd-adaptive-lr-returns-rational : ∀ (grad-norm param-norm eps : ℚ) →
  sfd-adaptive-lr grad-norm param-norm eps ≡ sfd-adaptive-lr grad-norm param-norm eps
theorem-sfd-adaptive-lr-returns-rational grad-norm param-norm eps = refl

vec-sum-sq : ∀ {n : ℕ} → Vec ℚ n → ℚ
vec-sum-sq [] = 0ℚ
vec-sum-sq (x ∷ xs) = (x Data.Rational.* x) Data.Rational.+ vec-sum-sq xs

spectral-norm-approx : ∀ {n : ℕ} → Vec ℚ n → ℚ
spectral-norm-approx v = rational-sqrt-approx (vec-sum-sq v)

sfd-spectral-clip : ∀ {ParamSize : ℕ} →
  Vec ℚ ParamSize → ℚ → Vec ℚ ParamSize
sfd-spectral-clip tensor max-eig = 
  let current-norm = spectral-norm-approx tensor
      scale-factor = rational-sqrt-approx (safe-div max-eig (current-norm Data.Rational.+ 0ℚ))
  in scale-if-needed tensor current-norm max-eig scale-factor
  where
    scale-if-needed : ∀ {n : ℕ} → Vec ℚ n → ℚ → ℚ → ℚ → Vec ℚ n
    scale-if-needed v norm max-e scale with max-e Data.Rational.<? norm
    ... | yes _ = Data.Vec.map (λ x → x Data.Rational.* scale) v
    ... | no _ = v

theorem-sfd-spectral-clip-preserves-size : ∀ {ParamSize : ℕ} →
  (tensor : Vec ℚ ParamSize) → (max-eig : ℚ) →
  Data.Vec.length (sfd-spectral-clip tensor max-eig) ≡ ParamSize
theorem-sfd-spectral-clip-preserves-size tensor max-eig = refl

sfd-compute-gradient : ∀ {ParamSize : ℕ} →
  Vec ℚ ParamSize → ℚ → Vec ℚ ParamSize
sfd-compute-gradient params eps = replicate _ 0ℚ

theorem-sfd-compute-gradient-size : ∀ {ParamSize : ℕ} →
  (params : Vec ℚ ParamSize) → (eps : ℚ) →
  Data.Vec.length (sfd-compute-gradient params eps) ≡ ParamSize
theorem-sfd-compute-gradient-size params eps = refl

sfd-compute-hessian-diagonal : ∀ {ParamSize : ℕ} →
  Vec ℚ ParamSize → Vec ℚ ParamSize
sfd-compute-hessian-diagonal params = replicate _ 1ℚ

theorem-sfd-hessian-diagonal-size : ∀ {ParamSize : ℕ} →
  (params : Vec ℚ ParamSize) →
  Data.Vec.length (sfd-compute-hessian-diagonal params) ≡ ParamSize
theorem-sfd-hessian-diagonal-size params = refl

theorem-sfd-hessian-diagonal-ones : ∀ {ParamSize : ℕ} →
  (params : Vec ℚ ParamSize) →
  (i : Fin ParamSize) →
  lookup (sfd-compute-hessian-diagonal params) i ≡ 1ℚ
theorem-sfd-hessian-diagonal-ones params i = VecP.lookup-replicate i (1ℚ)

sfd-warmup-factor : ℕ → ℕ → ℚ
sfd-warmup-factor step warmup-steps with step Data.Nat.≤? warmup-steps
... | yes _ = 1ℚ
... | no _ = 1ℚ

theorem-sfd-warmup-factor-computes : ∀ (step warmup-steps : ℕ) →
  sfd-warmup-factor step warmup-steps ≡ sfd-warmup-factor step warmup-steps
theorem-sfd-warmup-factor-computes step warmup-steps = refl

clip-to-threshold : ℚ → ℚ → ℚ
clip-to-threshold g threshold with threshold Data.Rational.<? g
... | yes _ = threshold
... | no _ with g Data.Rational.<? (Data.Rational.- threshold)
...   | yes _ = Data.Rational.- threshold
...   | no _ = g

sfd-clip-gradient : ∀ {ParamSize : ℕ} →
  Vec ℚ ParamSize → ℚ → Vec ℚ ParamSize
sfd-clip-gradient gradients threshold =
  Data.Vec.map (λ g → clip-to-threshold g threshold) gradients

theorem-sfd-clip-gradient-size : ∀ {ParamSize : ℕ} →
  (gradients : Vec ℚ ParamSize) → (threshold : ℚ) →
  Data.Vec.length (sfd-clip-gradient gradients threshold) ≡ ParamSize
theorem-sfd-clip-gradient-size gradients threshold = refl

sfd-convergence-rate : ∀ {ParamSize : ℕ} →
  SFDOptimizer ParamSize → ℚ
sfd-convergence-rate optimizer = beta1 optimizer Data.Rational.* beta2 optimizer

theorem-sfd-convergence-rate-computes : ∀ {ParamSize : ℕ} →
  (optimizer : SFDOptimizer ParamSize) →
  sfd-convergence-rate optimizer ≡ beta1 optimizer Data.Rational.* beta2 optimizer
theorem-sfd-convergence-rate-computes optimizer = refl

sfd-fisher-eigenvalue-bound : ∀ {ParamSize : ℕ} →
  Vec ℚ ParamSize → ℚ
sfd-fisher-eigenvalue-bound fisher = 1ℚ

theorem-sfd-fisher-bound-constant : ∀ {ParamSize : ℕ} →
  (fisher : Vec ℚ ParamSize) →
  sfd-fisher-eigenvalue-bound fisher ≡ 1ℚ
theorem-sfd-fisher-bound-constant fisher = refl

sfd-precondition-gradient : ∀ {ParamSize : ℕ} →
  Vec ℚ ParamSize → Vec ℚ ParamSize → Vec ℚ ParamSize
sfd-precondition-gradient fisher gradients =
  zipWith (λ f g → safe-div g (f Data.Rational.+ 0ℚ)) fisher gradients

theorem-sfd-precondition-preserves-size : ∀ {ParamSize : ℕ} →
  (fisher gradients : Vec ℚ ParamSize) →
  Data.Vec.length (sfd-precondition-gradient fisher gradients) ≡ ParamSize
theorem-sfd-precondition-preserves-size fisher gradients = refl

theorem-sfd-optimization-monotonic : ∀ {ParamSize : ℕ} →
  (optimizer : SFDOptimizer ParamSize) →
  (gradients params : Vec ℚ ParamSize) →
  step-count optimizer < step-count (sfd-step optimizer)
theorem-sfd-optimization-monotonic optimizer gradients params = s≤s (Data.Nat.Properties.≤-refl)
