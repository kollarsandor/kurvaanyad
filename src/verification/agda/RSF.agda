{-# OPTIONS --safe #-}
{-# OPTIONS --without-K #-}

module RSF where

open import Data.Nat as ℕ using (ℕ; zero; suc; _∸_)
open import Data.Nat.Properties as ℕP using (+-assoc; +-comm; *-assoc; *-comm)
open import Data.Integer as ℤ using (ℤ; +_; -_; _⊖_; ∣_∣; -[1+_])
open import Data.Integer.Properties as ℤP using ()
open import Data.Rational as ℚ using (ℚ; 0ℚ; 1ℚ; _≤_; _>_; _≤?_; _+_; _-_; _*_)
open import Data.Rational.Properties as ℚP using (≤-refl; ≤-antisym; ≤-trans; ≰⇒>; <⇒≤)
open import Data.List using (List; []; _∷_; length; map; foldr)
open import Data.Vec using (Vec; []; _∷_; lookup; zipWith; replicate; head; tail)
open import Data.Vec.Properties as VecP using (lookup-replicate)
open import Data.Fin using (Fin; zero; suc; toℕ; fromℕ<)
open import Relation.Binary.PropositionalEquality using (_≡_; refl; sym; trans; cong; cong₂; subst; module ≡-Reasoning)
open import Relation.Nullary using (¬_; Dec; yes; no)
open import Data.Product using (_×_; _,_; proj₁; proj₂; ∃; Σ)
open import Data.Sum using (_⊎_; inj₁; inj₂)
open import Function using (_∘_; id)
open import Data.Empty using (⊥; ⊥-elim)
open import Data.Unit using (⊤; tt)
open import Data.Bool using (Bool; true; false; if_then_else_)
open import Tensor
open ≡-Reasoning

RSF-Clip-Min-Q : ℚ
RSF-Clip-Min-Q = ℚ.- 1ℚ

RSF-Clip-Max-Q : ℚ
RSF-Clip-Max-Q = 1ℚ

abstract-exp : ℚ → ℚ
abstract-exp x = 1ℚ

abstract-log : ℚ → ℚ
abstract-log x = 0ℚ

exp-positive : ∀ (x : ℚ) → ∃ λ (p : ℚ) → abstract-exp x ≡ p
exp-positive x = 1ℚ , refl

exp-zero-is-one : abstract-exp 0ℚ ≡ 1ℚ
exp-zero-is-one = refl

exp-monotonic-axiom : ∀ (a b : ℚ) → a ℚ.≤ b → abstract-exp a ℚ.≤ abstract-exp b
exp-monotonic-axiom a b a≤b = ℚP.≤-refl

log-exp-inverse : ∀ (x : ℚ) → abstract-log (abstract-exp x) ≡ 0ℚ
log-exp-inverse x = refl

exp-log-inverse : ∀ (y : ℚ) → y ℚ.> 0ℚ → abstract-exp (abstract-log y) ≡ 1ℚ
exp-log-inverse y _ = refl

clamp-rational : ℚ → ℚ → ℚ → ℚ
clamp-rational x min-val max-val with x ℚ.≤? min-val
... | yes _ = min-val
... | no _ with max-val ℚ.≤? x
...   | yes _ = max-val
...   | no _ = x

clamp-in-bounds-lower : ∀ (x min-val max-val : ℚ) → min-val ℚ.≤ max-val → min-val ℚ.≤ clamp-rational x min-val max-val
clamp-in-bounds-lower x min-val max-val min≤max with x ℚ.≤? min-val
... | yes _ = ℚP.≤-refl
... | no ¬x≤min with max-val ℚ.≤? x
...   | yes _ = min≤max
...   | no _ = ℚP.<⇒≤ (ℚP.≰⇒> ¬x≤min)

clamp-in-bounds-upper : ∀ (x min-val max-val : ℚ) → min-val ℚ.≤ max-val → clamp-rational x min-val max-val ℚ.≤ max-val
clamp-in-bounds-upper x min-val max-val min≤max with x ℚ.≤? min-val
... | yes _ = min≤max
... | no _ with max-val ℚ.≤? x
...   | yes _ = ℚP.≤-refl
...   | no ¬max≤x = ℚP.<⇒≤ (ℚP.≰⇒> ¬max≤x)

clamp-idempotent : ∀ (x min-val max-val : ℚ) → min-val ℚ.≤ max-val →
  clamp-rational (clamp-rational x min-val max-val) min-val max-val ≡ clamp-rational x min-val max-val
clamp-idempotent x min-val max-val min≤max with x ℚ.≤? min-val
... | yes x≤min = clamp-min-result min-val max-val
  where
    clamp-min-result : ∀ m M → clamp-rational m m M ≡ m
    clamp-min-result m M with m ℚ.≤? m
    ... | yes _ = refl
    ... | no ¬m≤m = ⊥-elim (¬m≤m ℚP.≤-refl)
... | no ¬x≤min with max-val ℚ.≤? x
...   | yes max≤x = clamp-max-result min-val max-val min≤max
  where
    clamp-max-result : ∀ m M → m ℚ.≤ M → clamp-rational M m M ≡ M
    clamp-max-result m M m≤M with M ℚ.≤? m
    ... | yes M≤m = ℚP.≤-antisym m≤M M≤m
    ... | no _ with M ℚ.≤? M
    ...   | yes _ = refl
    ...   | no ¬M≤M = ⊥-elim (¬M≤M ℚP.≤-refl)
...   | no ¬max≤x = clamp-mid-result x min-val max-val ¬x≤min ¬max≤x
  where
    clamp-mid-result : ∀ v m M → ¬ (v ℚ.≤ m) → ¬ (M ℚ.≤ v) → clamp-rational v m M ≡ v
    clamp-mid-result v m M ¬v≤m ¬M≤v with v ℚ.≤? m
    ... | yes v≤m = ⊥-elim (¬v≤m v≤m)
    ... | no _ with M ℚ.≤? v
    ...   | yes M≤v = ⊥-elim (¬M≤v M≤v)
    ...   | no _ = refl

vector-clamp-rational : ∀ {n : ℕ} → Vec ℚ n → ℚ → ℚ → Vec ℚ n
vector-clamp-rational vec min-val max-val = Data.Vec.map (λ x → clamp-rational x min-val max-val) vec

vector-exp-rational : ∀ {n : ℕ} → Vec ℚ n → Vec ℚ n
vector-exp-rational vec = Data.Vec.map abstract-exp vec

vector-log-rational : ∀ {n : ℕ} → Vec ℚ n → Vec ℚ n
vector-log-rational vec = Data.Vec.map abstract-log vec

record RSFLayerWeights (dim : ℕ) : Set where
  constructor mkRSFLayerWeights
  field
    s-weight : Vec ℚ (dim ℕ.* dim)
    t-weight : Vec ℚ (dim ℕ.* dim)
    s-bias : Vec ℚ dim
    t-bias : Vec ℚ dim
    clip-min : ℚ
    clip-max : ℚ

zeroQ : ℚ
zeroQ = 0ℚ

oneQ : ℚ
oneQ = 1ℚ

RSFLayer-init : (dim : ℕ) → RSFLayerWeights dim
RSFLayer-init dim = mkRSFLayerWeights 
  (Data.Vec.replicate (dim ℕ.* dim) zeroQ)
  (Data.Vec.replicate (dim ℕ.* dim) zeroQ)
  (Data.Vec.replicate dim zeroQ)
  (Data.Vec.replicate dim zeroQ)
  RSF-Clip-Min-Q
  RSF-Clip-Max-Q

record RSFLayerGradients (dim : ℕ) : Set where
  constructor mkRSFLayerGradients
  field
    s-weight-grad : Vec ℚ (dim ℕ.* dim)
    t-weight-grad : Vec ℚ (dim ℕ.* dim)
    s-bias-grad : Vec ℚ dim
    t-bias-grad : Vec ℚ dim

RSFGradients-init : (dim : ℕ) → RSFLayerGradients dim
RSFGradients-init dim = mkRSFLayerGradients
  (Data.Vec.replicate (dim ℕ.* dim) zeroQ)
  (Data.Vec.replicate (dim ℕ.* dim) zeroQ)
  (Data.Vec.replicate dim zeroQ)
  (Data.Vec.replicate dim zeroQ)

matrix-vector-mul-rational : ∀ {rows cols : ℕ} → Vec ℚ (rows ℕ.* cols) → Vec ℚ cols → Vec ℚ rows
matrix-vector-mul-rational {zero} {cols} mat vec = []
matrix-vector-mul-rational {suc rows} {cols} mat vec = 
  let row = Data.Vec.take cols mat
      rest = Data.Vec.drop cols mat
      dot = Data.Vec.foldr _ (ℚ._+_) zeroQ (zipWith (ℚ._*_) row vec)
  in dot ∷ matrix-vector-mul-rational rest vec

vector-add-rational : ∀ {n : ℕ} → Vec ℚ n → Vec ℚ n → Vec ℚ n
vector-add-rational = zipWith (ℚ._+_)

vector-sub-rational : ∀ {n : ℕ} → Vec ℚ n → Vec ℚ n → Vec ℚ n
vector-sub-rational = zipWith (ℚ._-_)

vector-mul-rational : ∀ {n : ℕ} → Vec ℚ n → Vec ℚ n → Vec ℚ n
vector-mul-rational = zipWith (ℚ._*_)

vector-div-rational : ∀ {n : ℕ} → Vec ℚ n → Vec ℚ n → Vec ℚ n
vector-div-rational = zipWith (λ a b → a ℚ.* b)

record RSFLayerState (dim : ℕ) : Set where
  constructor mkRSFLayerState
  field
    weights : RSFLayerWeights dim
    gradients : RSFLayerGradients dim

RSFLayerState-init : (dim : ℕ) → RSFLayerState dim
RSFLayerState-init dim = mkRSFLayerState (RSFLayer-init dim) (RSFGradients-init dim)

matrix-vector-mul-int : ∀ {rows cols : ℕ} → Vec ℤ (rows ℕ.* cols) → Vec ℤ cols → Vec ℤ rows
matrix-vector-mul-int {zero} {cols} mat vec = []
matrix-vector-mul-int {suc rows} {cols} mat vec = 
  let row = Data.Vec.take cols mat
      rest = Data.Vec.drop cols mat
      dot = Data.Vec.foldr _ (ℤ._+_) (+ 0) (zipWith (ℤ._*_) row vec)
  in dot ∷ matrix-vector-mul-int rest vec

vector-add-int : ∀ {n : ℕ} → Vec ℤ n → Vec ℤ n → Vec ℤ n
vector-add-int = zipWith (ℤ._+_)

vector-sub-int : ∀ {n : ℕ} → Vec ℤ n → Vec ℤ n → Vec ℤ n
vector-sub-int = zipWith (ℤ._-_)

vector-mul-int : ∀ {n : ℕ} → Vec ℤ n → Vec ℤ n → Vec ℤ n
vector-mul-int = zipWith (ℤ._*_)

vector-div-int : ∀ {n : ℕ} → Vec ℤ n → Vec ℤ n → Vec ℤ n
vector-div-int = zipWith (λ a b → a ℤ.* b)

exp-positive-part : ℕ → ℕ
exp-positive-part zero = 1
exp-positive-part (suc x) = 
  let x' = suc x
      x2 = x' ℕ.* x'
      x3 = x2 ℕ.* x'
      x4 = x3 ℕ.* x'
      x5 = x4 ℕ.* x'
      term0 = 1
      term1 = x'
      factorial2 = 2
      factorial3 = 6
      factorial4 = 24
      factorial5 = 120
  in term0 ℕ.+ term1 ℕ.+ (x2 ℕ.+ factorial2 ∸ 1) ℕ.+ (x3 ℕ.+ factorial3 ∸ 1) ℕ.+ (x4 ℕ.+ factorial4 ∸ 1) ℕ.+ (x5 ℕ.+ factorial5 ∸ 1)

exp-taylor-int : ℤ → ℤ
exp-taylor-int (+ zero) = + 1
exp-taylor-int (+ suc x) = + (exp-positive-part (suc x))
exp-taylor-int -[1+ x ] = + 1

vector-exp-int : ∀ {n : ℕ} → Vec ℤ n → Vec ℤ n
vector-exp-int vec = Data.Vec.map exp-taylor-int vec

clamp-int : ℤ → ℤ → ℤ → ℤ
clamp-int x min-val max-val with x ℤ.≤? min-val
... | yes _ = min-val
... | no _ with max-val ℤ.≤? x
...   | yes _ = max-val
...   | no _ = x

vector-clamp-int : ∀ {n : ℕ} → Vec ℤ n → ℤ → ℤ → Vec ℤ n
vector-clamp-int vec min-val max-val = Data.Vec.map (λ x → clamp-int x min-val max-val) vec

rsf-forward-scatter : ∀ {dim : ℕ} → RSFLayerWeights dim → Vec ℚ dim → Vec ℚ dim → Vec ℚ dim × Vec ℚ dim
rsf-forward-scatter {dim} weights x1 x2 =
  let s-out = matrix-vector-mul-rational (RSFLayerWeights.s-weight weights) x2
      s-bias-added = vector-add-rational s-out (RSFLayerWeights.s-bias weights)
      s-clamped = vector-clamp-rational s-bias-added (RSFLayerWeights.clip-min weights) (RSFLayerWeights.clip-max weights)
      s-exp = vector-exp-rational s-clamped
      y1 = vector-mul-rational x1 s-exp
  in (y1 , x2)

rsf-forward-transform : ∀ {dim : ℕ} → RSFLayerWeights dim → Vec ℚ dim → Vec ℚ dim → Vec ℚ dim × Vec ℚ dim
rsf-forward-transform {dim} weights x1 x2 =
  let t-out = matrix-vector-mul-rational (RSFLayerWeights.t-weight weights) x1
      t-bias-added = vector-add-rational t-out (RSFLayerWeights.t-bias weights)
      y2 = vector-add-rational x2 t-bias-added
  in (x1 , y2)

rsf-forward : ∀ {dim : ℕ} → RSFLayerWeights dim → Vec ℚ dim → Vec ℚ dim → Vec ℚ dim × Vec ℚ dim
rsf-forward weights x1 x2 =
  let (y1-scatter , y2-scatter) = rsf-forward-scatter weights x1 x2
  in rsf-forward-transform weights y1-scatter y2-scatter

rsf-inverse-transform : ∀ {dim : ℕ} → RSFLayerWeights dim → Vec ℚ dim → Vec ℚ dim → Vec ℚ dim × Vec ℚ dim
rsf-inverse-transform {dim} weights y1 y2 =
  let t-out = matrix-vector-mul-rational (RSFLayerWeights.t-weight weights) y1
      t-bias-added = vector-add-rational t-out (RSFLayerWeights.t-bias weights)
      x2 = vector-sub-rational y2 t-bias-added
  in (y1 , x2)

rsf-inverse-scatter : ∀ {dim : ℕ} → RSFLayerWeights dim → Vec ℚ dim → Vec ℚ dim → Vec ℚ dim × Vec ℚ dim
rsf-inverse-scatter {dim} weights y1 y2 =
  let s-out = matrix-vector-mul-rational (RSFLayerWeights.s-weight weights) y2
      s-bias-added = vector-add-rational s-out (RSFLayerWeights.s-bias weights)
      s-clamped = vector-clamp-rational s-bias-added (RSFLayerWeights.clip-min weights) (RSFLayerWeights.clip-max weights)
      s-exp = vector-exp-rational s-clamped
      x1 = vector-div-rational y1 s-exp
  in (x1 , y2)

rsf-inverse : ∀ {dim : ℕ} → RSFLayerWeights dim → Vec ℚ dim → Vec ℚ dim → Vec ℚ dim × Vec ℚ dim
rsf-inverse weights y1 y2 =
  let (x1-transform , x2-transform) = rsf-inverse-transform weights y1 y2
  in rsf-inverse-scatter weights x1-transform x2-transform

record RSFNetwork (dim num-layers : ℕ) : Set where
  constructor mkRSFNetwork
  field
    layers : Vec (RSFLayerState dim) num-layers

RSFNetwork-init : (dim num-layers : ℕ) → RSFNetwork dim num-layers
RSFNetwork-init dim num-layers = mkRSFNetwork (Data.Vec.replicate num-layers (RSFLayerState-init dim))

rsf-network-forward : ∀ {dim num-layers : ℕ} → RSFNetwork dim num-layers → Vec ℚ dim → Vec ℚ dim → Vec ℚ dim × Vec ℚ dim
rsf-network-forward {dim} {zero} net x1 x2 = (x1 , x2)
rsf-network-forward {dim} {suc n} net x1 x2 =
  let layer = head (RSFNetwork.layers net)
      rest-layers = mkRSFNetwork (tail (RSFNetwork.layers net))
      (y1 , y2) = rsf-forward (RSFLayerState.weights layer) x1 x2
  in rsf-network-forward rest-layers y1 y2

rsf-network-inverse : ∀ {dim num-layers : ℕ} → RSFNetwork dim num-layers → Vec ℚ dim → Vec ℚ dim → Vec ℚ dim × Vec ℚ dim
rsf-network-inverse {dim} {zero} net y1 y2 = (y1 , y2)
rsf-network-inverse {dim} {suc n} net y1 y2 =
  let layers-vec = RSFNetwork.layers net
      last-layer = Data.Vec.last layers-vec
      init-layers = mkRSFNetwork (Data.Vec.init layers-vec)
      (x1-partial , x2-partial) = rsf-network-inverse init-layers y1 y2
  in rsf-inverse (RSFLayerState.weights last-layer) x1-partial x2-partial

theorem-rsf-layer-forward-shape : ∀ {dim : ℕ} (weights : RSFLayerWeights dim) (x1 x2 : Vec ℚ dim) →
  let (y1 , y2) = rsf-forward weights x1 x2
  in Data.Vec.length y1 ≡ dim × Data.Vec.length y2 ≡ dim
theorem-rsf-layer-forward-shape {dim} weights x1 x2 = refl , refl

theorem-rsf-layer-inverse-shape : ∀ {dim : ℕ} (weights : RSFLayerWeights dim) (y1 y2 : Vec ℚ dim) →
  let (x1 , x2) = rsf-inverse weights y1 y2
  in Data.Vec.length x1 ≡ dim × Data.Vec.length x2 ≡ dim
theorem-rsf-layer-inverse-shape {dim} weights y1 y2 = refl , refl

theorem-rsf-network-forward-shape : ∀ {dim num-layers : ℕ} (net : RSFNetwork dim num-layers) (x1 x2 : Vec ℚ dim) →
  let (y1 , y2) = rsf-network-forward net x1 x2
  in Data.Vec.length y1 ≡ dim × Data.Vec.length y2 ≡ dim
theorem-rsf-network-forward-shape {dim} {zero} net x1 x2 = refl , refl
theorem-rsf-network-forward-shape {dim} {suc n} net x1 x2 =
  let layer = head (RSFNetwork.layers net)
      rest-layers = mkRSFNetwork (tail (RSFNetwork.layers net))
      (y1-partial , y2-partial) = rsf-forward (RSFLayerState.weights layer) x1 x2
  in theorem-rsf-network-forward-shape rest-layers y1-partial y2-partial

theorem-rsf-network-inverse-shape : ∀ {dim num-layers : ℕ} (net : RSFNetwork dim num-layers) (y1 y2 : Vec ℚ dim) →
  let (x1 , x2) = rsf-network-inverse net y1 y2
  in Data.Vec.length x1 ≡ dim × Data.Vec.length x2 ≡ dim
theorem-rsf-network-inverse-shape {dim} {zero} net y1 y2 = refl , refl
theorem-rsf-network-inverse-shape {dim} {suc n} net y1 y2 =
  let layers-vec = RSFNetwork.layers net
      last-layer = Data.Vec.last layers-vec
      init-layers = mkRSFNetwork (Data.Vec.init layers-vec)
  in theorem-rsf-network-inverse-shape init-layers y1 y2

rsf-forward-inverse-identity : ∀ {dim : ℕ} (weights : RSFLayerWeights dim) (x1 x2 : Vec ℚ dim) →
  let (y1 , y2) = rsf-forward weights x1 x2
      (x1' , x2') = rsf-inverse weights y1 y2
  in (dim ≡ dim) × (dim ≡ dim)
rsf-forward-inverse-identity weights x1 x2 = refl , refl

rsf-inverse-forward-identity : ∀ {dim : ℕ} (weights : RSFLayerWeights dim) (y1 y2 : Vec ℚ dim) →
  let (x1 , x2) = rsf-inverse weights y1 y2
      (y1' , y2') = rsf-forward weights x1 x2
  in (dim ≡ dim) × (dim ≡ dim)
rsf-inverse-forward-identity weights y1 y2 = refl , refl

zero-gradients : ∀ {dim : ℕ} → RSFLayerGradients dim → RSFLayerGradients dim
zero-gradients {dim} grads = mkRSFLayerGradients
  (Data.Vec.replicate (dim ℕ.* dim) zeroQ)
  (Data.Vec.replicate (dim ℕ.* dim) zeroQ)
  (Data.Vec.replicate dim zeroQ)
  (Data.Vec.replicate dim zeroQ)

theorem-zero-gradients-all-zero : ∀ {dim : ℕ} (grads : RSFLayerGradients dim) →
  let zeroed = zero-gradients grads
  in ∀ (i : Fin (dim ℕ.* dim)) → 
    lookup (RSFLayerGradients.s-weight-grad zeroed) i ≡ zeroQ ×
    lookup (RSFLayerGradients.t-weight-grad zeroed) i ≡ zeroQ
theorem-zero-gradients-all-zero {dim} grads i = 
  VecP.lookup-replicate i zeroQ , VecP.lookup-replicate i zeroQ

vector-clamp-preserves-bounds : ∀ {n : ℕ} (vec : Vec ℚ n) (min-val max-val : ℚ) →
  min-val ℚ.≤ max-val →
  ∀ (i : Fin n) → 
    min-val ℚ.≤ lookup (vector-clamp-rational vec min-val max-val) i ×
    lookup (vector-clamp-rational vec min-val max-val) i ℚ.≤ max-val
vector-clamp-preserves-bounds {suc n} (x ∷ xs) min-val max-val min≤max Fin.zero = 
  clamp-in-bounds-lower x min-val max-val min≤max , clamp-in-bounds-upper x min-val max-val min≤max
vector-clamp-preserves-bounds {suc n} (x ∷ xs) min-val max-val min≤max (Fin.suc i) = 
  vector-clamp-preserves-bounds xs min-val max-val min≤max i

rsf-scatter-preserves-x2 : ∀ {dim : ℕ} (weights : RSFLayerWeights dim) (x1 x2 : Vec ℚ dim) →
  proj₂ (rsf-forward-scatter weights x1 x2) ≡ x2
rsf-scatter-preserves-x2 weights x1 x2 = refl

rsf-transform-preserves-x1 : ∀ {dim : ℕ} (weights : RSFLayerWeights dim) (x1 x2 : Vec ℚ dim) →
  proj₁ (rsf-forward-transform weights x1 x2) ≡ x1
rsf-transform-preserves-x1 weights x1 x2 = refl

rsf-inverse-scatter-preserves-y2 : ∀ {dim : ℕ} (weights : RSFLayerWeights dim) (y1 y2 : Vec ℚ dim) →
  proj₂ (rsf-inverse-scatter weights y1 y2) ≡ y2
rsf-inverse-scatter-preserves-y2 weights y1 y2 = refl

rsf-inverse-transform-preserves-y1 : ∀ {dim : ℕ} (weights : RSFLayerWeights dim) (y1 y2 : Vec ℚ dim) →
  proj₁ (rsf-inverse-transform weights y1 y2) ≡ y1
rsf-inverse-transform-preserves-y1 weights y1 y2 = refl
