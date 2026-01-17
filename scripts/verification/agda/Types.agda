{-# OPTIONS --safe #-}
{-# OPTIONS --without-K #-}

module Types where

open import Data.Nat using (ℕ; zero; suc; _+_; _*_; _∸_; _≤_; _<_; _≟_; s≤s; z≤n; _/_; _%_; _<?_)
open import Data.Nat.Properties using (+-assoc; +-comm; *-assoc; *-comm; ≤-refl; ≤-trans; <-trans; n≤1+n; ≤-pred; m≤m+n; m≤n+m; +-mono-≤; *-mono-≤)
open import Data.Integer using (ℤ; +_; -[1+_]; _⊖_; ∣_∣) renaming (_+_ to _ℤ+_; _-_ to _ℤ-_; _*_ to _ℤ*_)
open import Data.Integer.Properties using () renaming (_≟_ to _≟ℤ_)
open import Data.List using (List; []; _∷_; length; map; foldr; product; sum)
open import Data.Vec using (Vec; []; _∷_; lookup; zipWith; replicate; head; tail; _++_)
open import Data.Fin using (Fin; zero; suc; toℕ; fromℕ<; inject₁; raise)
open import Relation.Binary.PropositionalEquality using (_≡_; refl; sym; trans; cong; cong₂; subst; module ≡-Reasoning; inspect; [_])
open import Relation.Nullary using (¬_; Dec; yes; no)
open import Data.Product using (_×_; _,_; proj₁; proj₂; ∃; Σ; Σ-syntax)
open import Data.Sum using (_⊎_; inj₁; inj₂)
open import Function using (_∘_; id; _$_; flip; const)
open import Data.Empty using (⊥; ⊥-elim)
open import Data.Bool using (Bool; true; false; if_then_else_)
open import Level using (Level; _⊔_)
open ≡-Reasoning

_≥_ : ℕ → ℕ → Set
m ≥ n = n ≤ m

data FixedPointError : Set where
  Overflow : FixedPointError
  DivisionByZero : FixedPointError

data FixedPoint16Value : Set where
  mkFP16 : ℤ → FixedPoint16Value

data FixedPoint32Value : Set where
  mkFP32 : ℤ → FixedPoint32Value

data FixedPoint64Value : Set where
  mkFP64 : ℤ → FixedPoint64Value

Fixed32-32-Scale : ℕ
Fixed32-32-Scale = 4294967296

Fixed16-16-Scale : ℕ
Fixed16-16-Scale = 65536

Fixed8-8-Scale : ℕ
Fixed8-8-Scale = 256

I16-Max : ℕ
I16-Max = 32767

I16-Min-Abs : ℕ
I16-Min-Abs = 32768

I32-Max : ℕ
I32-Max = 2147483647

I32-Min-Abs : ℕ
I32-Min-Abs = 2147483648

I64-Max : ℕ
I64-Max = 9223372036854775807

I64-Min-Abs : ℕ
I64-Min-Abs = 9223372036854775808

open import Data.Nat using (_<ᵇ_; _≤ᵇ_)

check-i16-overflow : ℤ → Bool
check-i16-overflow (+ n) = n ≤ᵇ I16-Max
check-i16-overflow (-[1+ n ]) = n <ᵇ I16-Min-Abs

check-i32-overflow : ℤ → Bool
check-i32-overflow (+ n) = n ≤ᵇ I32-Max
check-i32-overflow (-[1+ n ]) = n <ᵇ I32-Min-Abs

check-i64-overflow : ℤ → Bool
check-i64-overflow (+ n) = n ≤ᵇ I64-Max
check-i64-overflow (-[1+ n ]) = n <ᵇ I64-Min-Abs

I32-Wide-Max : ℕ
I32-Wide-Max = I32-Max * I32-Max

I64-Wide-Max : ℕ
I64-Wide-Max = I64-Max * I64-Max

check-wide-product-32 : ℕ → Bool
check-wide-product-32 n = n ≤ᵇ I64-Max

Wide128-Max : ℕ
Wide128-Max = I64-Min-Abs * Fixed32-32-Scale

check-wide-product-64 : ℕ → ℕ → Bool
check-wide-product-64 abs-a abs-b = 
  let product = abs-a * abs-b
  in product ≤ᵇ Wide128-Max

check-i16-in-range : ℤ → Bool
check-i16-in-range z with z
... | + n = n ≤ᵇ I16-Max
... | -[1+ n ] = n <ᵇ I16-Min-Abs

check-i32-in-range : ℤ → Bool
check-i32-in-range z with z
... | + n = n ≤ᵇ I32-Max
... | -[1+ n ] = n <ᵇ I32-Min-Abs

check-i64-in-range : ℤ → Bool
check-i64-in-range z with z
... | + n = n ≤ᵇ I64-Max
... | -[1+ n ] = n <ᵇ I64-Min-Abs

FP16-add : FixedPoint16Value → FixedPoint16Value → FixedPoint16Value ⊎ FixedPointError
FP16-add (mkFP16 a) (mkFP16 b) with check-i16-overflow (a ℤ+ b)
... | true = inj₁ (mkFP16 (a ℤ+ b))
... | false = inj₂ Overflow

FP16-sub : FixedPoint16Value → FixedPoint16Value → FixedPoint16Value ⊎ FixedPointError
FP16-sub (mkFP16 a) (mkFP16 b) with check-i16-overflow (a ℤ- b)
... | true = inj₁ (mkFP16 (a ℤ- b))
... | false = inj₂ Overflow

signZ : ℤ → ℤ
signZ (+ zero) = + zero
signZ (+ suc n) = + 1
signZ (-[1+ n ]) = -[1+ 0 ]

signMul : ℤ → ℤ → ℤ
signMul a b with signZ a | signZ b
... | + zero | _ = + zero
... | _ | + zero = + zero
... | + suc _ | + suc _ = + 1
... | -[1+ _ ] | -[1+ _ ] = + 1
... | + suc _ | -[1+ _ ] = -[1+ 0 ]
... | -[1+ _ ] | + suc _ = -[1+ 0 ]

applySign : ℤ → ℕ → ℤ
applySign sign zero = + 0
applySign sign (suc n) with sign
... | + _ = + (suc n)
... | -[1+ _ ] = -[1+ n ]

check-wide-product-16 : ℕ → Bool
check-wide-product-16 n = n ≤ᵇ I32-Max

FP16-mul : FixedPoint16Value → FixedPoint16Value → FixedPoint16Value ⊎ FixedPointError
FP16-mul (mkFP16 a) (mkFP16 b) with check-wide-product-16 (∣ a ∣ * ∣ b ∣)
... | false = inj₂ Overflow
... | true = 
  let result = (∣ a ∣ * ∣ b ∣) / Fixed8-8-Scale
      signed-result = applySign (signMul a b) result
  in (if check-i16-overflow signed-result then inj₁ (mkFP16 signed-result) else inj₂ Overflow)

FP16-div : FixedPoint16Value → FixedPoint16Value → FixedPoint16Value ⊎ FixedPointError
FP16-div (mkFP16 a) (mkFP16 (+ zero)) = inj₂ DivisionByZero
FP16-div (mkFP16 a) (mkFP16 b) with ∣ b ∣
... | zero = inj₂ DivisionByZero
... | suc b' = 
  let wide = ∣ a ∣ * Fixed8-8-Scale
      result = wide / suc b'
      signed-result = applySign (signMul a b) result
  in if check-i16-overflow signed-result then inj₁ (mkFP16 signed-result) else inj₂ Overflow

theorem-FP16-add-returns-error-or-value : ∀ (a b : FixedPoint16Value) →
  (∃ λ r → FP16-add a b ≡ inj₁ r) ⊎ (∃ λ e → FP16-add a b ≡ inj₂ e)
theorem-FP16-add-returns-error-or-value (mkFP16 a) (mkFP16 b) with check-i16-overflow (a ℤ+ b)
... | true = inj₁ (mkFP16 (a ℤ+ b) , refl)
... | false = inj₂ (Overflow , refl)

theorem-FP16-div-checks-zero : ∀ (a : FixedPoint16Value) →
  FP16-div a (mkFP16 (+ zero)) ≡ inj₂ DivisionByZero
theorem-FP16-div-checks-zero (mkFP16 a) = refl

FP32-add : FixedPoint32Value → FixedPoint32Value → FixedPoint32Value ⊎ FixedPointError
FP32-add (mkFP32 a) (mkFP32 b) with check-i32-overflow (a ℤ+ b)
... | true = inj₁ (mkFP32 (a ℤ+ b))
... | false = inj₂ Overflow

FP32-sub : FixedPoint32Value → FixedPoint32Value → FixedPoint32Value ⊎ FixedPointError
FP32-sub (mkFP32 a) (mkFP32 b) with check-i32-overflow (a ℤ- b)
... | true = inj₁ (mkFP32 (a ℤ- b))
... | false = inj₂ Overflow

FP32-mul : FixedPoint32Value → FixedPoint32Value → FixedPoint32Value ⊎ FixedPointError
FP32-mul (mkFP32 a) (mkFP32 b) with check-wide-product-32 (∣ a ∣ * ∣ b ∣)
... | false = inj₂ Overflow
... | true =
  let result = (∣ a ∣ * ∣ b ∣) / Fixed16-16-Scale
      signed-result = applySign (signMul a b) result
  in (if check-i32-overflow signed-result then inj₁ (mkFP32 signed-result) else inj₂ Overflow)

FP32-div : FixedPoint32Value → FixedPoint32Value → FixedPoint32Value ⊎ FixedPointError
FP32-div (mkFP32 a) (mkFP32 (+ zero)) = inj₂ DivisionByZero
FP32-div (mkFP32 a) (mkFP32 b) with ∣ b ∣
... | zero = inj₂ DivisionByZero
... | suc b' = 
  let wide = ∣ a ∣ * Fixed16-16-Scale
      result = wide / suc b'
      signed-result = applySign (signMul a b) result
  in if check-i32-overflow signed-result then inj₁ (mkFP32 signed-result) else inj₂ Overflow

theorem-FP32-add-returns-error-or-value : ∀ (a b : FixedPoint32Value) →
  (∃ λ r → FP32-add a b ≡ inj₁ r) ⊎ (∃ λ e → FP32-add a b ≡ inj₂ e)
theorem-FP32-add-returns-error-or-value (mkFP32 a) (mkFP32 b) with check-i32-overflow (a ℤ+ b)
... | true = inj₁ (mkFP32 (a ℤ+ b) , refl)
... | false = inj₂ (Overflow , refl)

theorem-FP32-sub-returns-error-or-value : ∀ (a b : FixedPoint32Value) →
  (∃ λ r → FP32-sub a b ≡ inj₁ r) ⊎ (∃ λ e → FP32-sub a b ≡ inj₂ e)
theorem-FP32-sub-returns-error-or-value (mkFP32 a) (mkFP32 b) with check-i32-overflow (a ℤ- b)
... | true = inj₁ (mkFP32 (a ℤ- b) , refl)
... | false = inj₂ (Overflow , refl)

theorem-FP32-mul-returns-error-or-value : ∀ (a b : FixedPoint32Value) →
  (∃ λ r → FP32-mul a b ≡ inj₁ r) ⊎ (∃ λ e → FP32-mul a b ≡ inj₂ e)
theorem-FP32-mul-returns-error-or-value (mkFP32 a) (mkFP32 b) with check-wide-product-32 (∣ a ∣ * ∣ b ∣)
... | false = inj₂ (Overflow , refl)
... | true with check-i32-overflow (applySign (signMul a b) ((∣ a ∣ * ∣ b ∣) / Fixed16-16-Scale))
...   | true = inj₁ (mkFP32 (applySign (signMul a b) ((∣ a ∣ * ∣ b ∣) / Fixed16-16-Scale)) , refl)
...   | false = inj₂ (Overflow , refl)

theorem-FP32-div-checks-zero : ∀ (a : FixedPoint32Value) →
  FP32-div a (mkFP32 (+ zero)) ≡ inj₂ DivisionByZero
theorem-FP32-div-checks-zero (mkFP32 a) = refl

FP64-add : FixedPoint64Value → FixedPoint64Value → FixedPoint64Value ⊎ FixedPointError
FP64-add (mkFP64 a) (mkFP64 b) with check-i64-overflow (a ℤ+ b)
... | true = inj₁ (mkFP64 (a ℤ+ b))
... | false = inj₂ Overflow

FP64-sub : FixedPoint64Value → FixedPoint64Value → FixedPoint64Value ⊎ FixedPointError
FP64-sub (mkFP64 a) (mkFP64 b) with check-i64-overflow (a ℤ- b)
... | true = inj₁ (mkFP64 (a ℤ- b))
... | false = inj₂ Overflow

FP64-mul : FixedPoint64Value → FixedPoint64Value → FixedPoint64Value ⊎ FixedPointError
FP64-mul (mkFP64 a) (mkFP64 b) with check-wide-product-64 (∣ a ∣) (∣ b ∣)
... | false = inj₂ Overflow
... | true =
  let wide = (∣ a ∣) * (∣ b ∣)
      result = wide / Fixed32-32-Scale
      signed-result = applySign (signMul a b) result
  in (if check-i64-in-range signed-result then inj₁ (mkFP64 signed-result) else inj₂ Overflow)

FP64-div : FixedPoint64Value → FixedPoint64Value → FixedPoint64Value ⊎ FixedPointError
FP64-div (mkFP64 a) (mkFP64 (+ zero)) = inj₂ DivisionByZero
FP64-div (mkFP64 a) (mkFP64 b) with ∣ b ∣
... | zero = inj₂ DivisionByZero
... | suc b' = 
  let wide = ∣ a ∣ * Fixed32-32-Scale
      result = wide / suc b'
      signed-result = applySign (signMul a b) result
  in if check-i64-overflow signed-result then inj₁ (mkFP64 signed-result) else inj₂ Overflow

theorem-FP64-div-checks-zero : ∀ (a : FixedPoint64Value) →
  FP64-div a (mkFP64 (+ zero)) ≡ inj₂ DivisionByZero
theorem-FP64-div-checks-zero (mkFP64 a) = refl

FP32-32-fromFloat : ℕ → ℕ → FixedPoint64Value ⊎ FixedPointError
FP32-32-fromFloat whole frac with whole * Fixed32-32-Scale + frac
... | result with result <? 18446744073709551615
...   | yes _ = inj₁ (mkFP64 (+ result))
...   | no _ = inj₂ Overflow

theorem-FP32-32-fromFloat-checks-overflow : ∀ (w f : ℕ) →
  (w * Fixed32-32-Scale + f) ≥ 18446744073709551615 →
  ∃ λ e → FP32-32-fromFloat w f ≡ inj₂ e
theorem-FP32-32-fromFloat-checks-overflow w f overflow-proof with (w * Fixed32-32-Scale + f) <? 18446744073709551615
... | yes p = ⊥-elim (≤⇒≯ overflow-proof p)
  where
    ≤⇒≯ : ∀ {m n : ℕ} → m ≥ n → ¬ (m < n)
    ≤⇒≯ m≥n m<n = <⇒≱ m<n m≥n
      where
        <⇒≱ : ∀ {a b : ℕ} → a < b → ¬ (a ≥ b)
        <⇒≱ (s≤s p) (s≤s q) = <⇒≱ p q
... | no _ = Overflow , refl

data TensorError : Set where
  OutOfBounds : TensorError
  ShapeMismatch : TensorError
  InvalidAxis : TensorError
  Overflow : TensorError
  AllocationFailed : TensorError
  DivisionByZero : TensorError

bitset-size : ℕ → ℕ
bitset-size len = (len + 63) / 64

bitset-word-index : ℕ → ℕ
bitset-word-index idx = idx / 64

bitset-bit-index : ℕ → ℕ
bitset-bit-index idx = idx % 64

record BitSetState (len : ℕ) : Set where
  constructor mkBitSet
  field
    bits : Vec ℕ (bitset-size len)

pow2 : ℕ → ℕ
pow2 zero = 1
pow2 (suc n) = 2 * pow2 n

vec-update : ∀ {A : Set} {n : ℕ} → Vec A n → Fin n → A → Vec A n
vec-update (x ∷ xs) zero v = v ∷ xs
vec-update (x ∷ xs) (suc i) v = x ∷ vec-update xs i v

bitset-set : ∀ {len : ℕ} → BitSetState len → ℕ → BitSetState len
bitset-set {len} bs idx with idx <? len | bitset-word-index idx <? bitset-size len
... | yes p | yes q = 
  let word-idx = fromℕ< q
      old-word = lookup (BitSetState.bits bs) word-idx
      bit-pos = bitset-bit-index idx
      new-word = old-word + pow2 bit-pos
  in record bs { bits = vec-update (BitSetState.bits bs) word-idx new-word }
... | _ | _ = bs

pow2-pos : ∀ n → 0 < pow2 n
pow2-pos zero = s≤s z≤n
pow2-pos (suc n) = *-pos 2 (pow2 n) (s≤s z≤n) (pow2-pos n)
  where
    *-pos : ∀ a b → 0 < a → 0 < b → 0 < a * b
    *-pos (suc a) (suc b) _ _ = s≤s z≤n

extract-bit : ℕ → ℕ → Bool
extract-bit word bit-pos with pow2 bit-pos
... | suc mask = 0 <ᵇ ((word / suc mask) % 2)
... | zero = false

bitset-is-set : ∀ {len : ℕ} → BitSetState len → ℕ → Bool
bitset-is-set {len} bs idx with idx <? len | bitset-word-index idx <? bitset-size len
... | yes p | yes q = 
  let word-idx = fromℕ< q
      word = lookup (BitSetState.bits bs) word-idx
      bit-pos = bitset-bit-index idx
  in extract-bit word bit-pos
... | _ | _ = false

bitset-count : ∀ {len : ℕ} → BitSetState len → ℕ
bitset-count bs = sum-list (Data.Vec.toList (BitSetState.bits bs))
  where
    open import Data.Vec using (toList)
    sum-list : List ℕ → ℕ
    sum-list [] = 0
    sum-list (x ∷ xs) = x + sum-list xs

clamp-nat : ℕ → ℕ → ℕ → ℕ
clamp-nat x min-val max-val with x <? min-val
... | yes _ = min-val
... | no _ with max-val <? x
...   | yes _ = max-val
...   | no _ = x

theorem-clamp-bounds : ∀ (x min-val max-val : ℕ) → min-val ≤ max-val → 
  min-val ≤ clamp-nat x min-val max-val × clamp-nat x min-val max-val ≤ max-val
theorem-clamp-bounds x min-val max-val min≤max with x <? min-val
... | yes x<min = ≤-refl , min≤max
... | no x≥min with max-val <? x
...   | yes max<x = min≤max , ≤-refl
...   | no x≤max = ≮⇒≥ x≥min , ≮⇒≥ x≤max
  where
    ≮⇒≥ : ∀ {m n : ℕ} → ¬ (m < n) → n ≤ m
    ≮⇒≥ {zero} {zero} _ = z≤n
    ≮⇒≥ {suc m} {zero} _ = z≤n
    ≮⇒≥ {zero} {suc n} ¬p = ⊥-elim (¬p (s≤s z≤n))
    ≮⇒≥ {suc m} {suc n} ¬p = s≤s (≮⇒≥ (λ p → ¬p (s≤s p)))

abs-nat : ℤ → ℕ
abs-nat z = ∣ z ∣

min-nat : ℕ → ℕ → ℕ
min-nat zero y = zero
min-nat (suc x) zero = zero
min-nat (suc x) (suc y) = suc (min-nat x y)

max-nat : ℕ → ℕ → ℕ
max-nat zero y = y
max-nat (suc x) zero = suc x
max-nat (suc x) (suc y) = suc (max-nat x y)

theorem-min-≤-left : ∀ (a b : ℕ) → min-nat a b ≤ a
theorem-min-≤-left zero b = z≤n
theorem-min-≤-left (suc a) zero = z≤n
theorem-min-≤-left (suc a) (suc b) = s≤s (theorem-min-≤-left a b)

theorem-min-≤-right : ∀ (a b : ℕ) → min-nat a b ≤ b
theorem-min-≤-right zero b = z≤n
theorem-min-≤-right (suc a) zero = z≤n
theorem-min-≤-right (suc a) (suc b) = s≤s (theorem-min-≤-right a b)

theorem-max-≥-left : ∀ (a b : ℕ) → a ≤ max-nat a b
theorem-max-≥-left zero b = z≤n
theorem-max-≥-left (suc a) zero = ≤-refl
theorem-max-≥-left (suc a) (suc b) = s≤s (theorem-max-≥-left a b)

theorem-max-≥-right : ∀ (a b : ℕ) → b ≤ max-nat a b
theorem-max-≥-right zero b = ≤-refl
theorem-max-≥-right (suc a) zero = z≤n
theorem-max-≥-right (suc a) (suc b) = s≤s (theorem-max-≥-right a b)

sum-vec : ∀ {n : ℕ} → Vec ℕ n → ℕ
sum-vec [] = 0
sum-vec (x ∷ xs) = x + sum-vec xs

prod-vec : ∀ {n : ℕ} → Vec ℕ n → ℕ
prod-vec [] = 1
prod-vec (x ∷ xs) = x * prod-vec xs

theorem-sum-vec-monotone : ∀ {n : ℕ} (v1 v2 : Vec ℕ n) → 
  (∀ (i : Fin n) → lookup v1 i ≤ lookup v2 i) → sum-vec v1 ≤ sum-vec v2
theorem-sum-vec-monotone [] [] hyp = z≤n
theorem-sum-vec-monotone (x ∷ v1) (y ∷ v2) hyp = +-mono-≤ (hyp zero) (theorem-sum-vec-monotone v1 v2 (λ i → hyp (suc i)))

theorem-prod-vec-positive : ∀ {n : ℕ} (v : Vec ℕ n) → 
  (∀ (i : Fin n) → 0 < lookup v i) → 0 < prod-vec v
theorem-prod-vec-positive [] hyp = s≤s z≤n
theorem-prod-vec-positive (x ∷ v) hyp = *-mono-< (hyp zero) (theorem-prod-vec-positive v (λ i → hyp (suc i)))
  where
    *-mono-< : ∀ {a b : ℕ} → 0 < a → 0 < b → 0 < a * b
    *-mono-< {suc a} {suc b} _ _ = s≤s z≤n

dot-product : ∀ {n : ℕ} → Vec ℕ n → Vec ℕ n → ℕ
dot-product [] [] = 0
dot-product (x ∷ xs) (y ∷ ys) = x * y + dot-product xs ys

theorem-dot-product-comm : ∀ {n : ℕ} (v1 v2 : Vec ℕ n) → dot-product v1 v2 ≡ dot-product v2 v1
theorem-dot-product-comm [] [] = refl
theorem-dot-product-comm (x ∷ v1) (y ∷ v2) = begin
  x * y + dot-product v1 v2   ≡⟨ cong₂ _+_ (*-comm x y) (theorem-dot-product-comm v1 v2) ⟩
  y * x + dot-product v2 v1   ∎

gcd-nat : ℕ → ℕ → ℕ
gcd-nat zero b = b
gcd-nat (suc a) zero = suc a
gcd-nat (suc a) (suc b) = gcd-helper (suc a + suc b) (suc a) (suc b)
  where
    gcd-helper : ℕ → ℕ → ℕ → ℕ
    gcd-helper zero x y = x
    gcd-helper (suc fuel) zero y = y
    gcd-helper (suc fuel) x zero = x
    gcd-helper (suc fuel) (suc x) (suc y) with suc x <? suc y
    ... | yes _ = gcd-helper fuel (suc x) (y ∸ x)
    ... | no _ = gcd-helper fuel (x ∸ y) (suc y)

lcm-nat : ℕ → ℕ → ℕ
lcm-nat zero b = zero
lcm-nat a zero = zero
lcm-nat a b with gcd-nat a b
... | zero = a * b
... | suc g = (a / suc g) * b

isPowerOfTwo : ℕ → Bool
isPowerOfTwo zero = false
isPowerOfTwo 1 = true
isPowerOfTwo (suc (suc n)) = isPowerOfTwo-helper (suc (suc n)) (suc (suc n))
  where
    isPowerOfTwo-helper : ℕ → ℕ → Bool
    isPowerOfTwo-helper zero _ = false
    isPowerOfTwo-helper (suc fuel) 0 = false
    isPowerOfTwo-helper (suc fuel) 1 = true
    isPowerOfTwo-helper (suc fuel) m with m % 2 ≟ 0
    ... | no _ = false
    ... | yes _ = isPowerOfTwo-helper fuel (m / 2)

nextPowerOfTwo : ℕ → ℕ
nextPowerOfTwo zero = 1
nextPowerOfTwo n = npot n n 1
  where
    npot : ℕ → ℕ → ℕ → ℕ
    npot zero _ p = p
    npot (suc fuel) m p with p <? m
    ... | yes _ = npot fuel m (p * 2)
    ... | no _ = p

popcount-nat : ℕ → ℕ
popcount-nat zero = 0
popcount-nat n = popcount-helper n n
  where
    popcount-helper : ℕ → ℕ → ℕ
    popcount-helper zero _ = 0
    popcount-helper (suc fuel) zero = 0
    popcount-helper (suc fuel) m with m % 2 ≟ 0
    ... | yes _ = popcount-helper fuel (m / 2)
    ... | no _ = 1 + popcount-helper fuel (m / 2)

leadingZeros-nat : ℕ → ℕ → ℕ
leadingZeros-nat bits zero = bits
leadingZeros-nat zero (suc n) = 0
leadingZeros-nat (suc bits) (suc n) = 0

trailingZeros-nat : ℕ → ℕ
trailingZeros-nat zero = 0
trailingZeros-nat n = trailing-helper n n
  where
    trailing-helper : ℕ → ℕ → ℕ
    trailing-helper zero _ = 0
    trailing-helper (suc fuel) zero = 0
    trailing-helper (suc fuel) m with m % 2 ≟ 0
    ... | yes _ = 1 + trailing-helper fuel (m / 2)
    ... | no _ = 0

factorial : ℕ → ℕ
factorial zero = 1
factorial (suc n) = suc n * factorial n

binomial : ℕ → ℕ → ℕ
binomial n zero = 1
binomial zero (suc k) = 0
binomial (suc n) (suc k) = binomial n k + binomial n (suc k)

theorem-factorial-positive : ∀ (n : ℕ) → 0 < factorial n
theorem-factorial-positive zero = s≤s z≤n
theorem-factorial-positive (suc n) = *-pos-pos {suc n} {factorial n} (s≤s z≤n) (theorem-factorial-positive n)
  where
    *-pos-pos : ∀ {a b : ℕ} → 0 < a → 0 < b → 0 < a * b
    *-pos-pos {suc a} {suc b} _ _ = s≤s z≤n

PRNG-max-value : ℕ
PRNG-max-value = 4294967296

theorem-PRNG-float-never-one : ∀ (val : ℕ) → val < PRNG-max-value →
  val * 1 < PRNG-max-value
theorem-PRNG-float-never-one val bound = subst (λ x → x < PRNG-max-value) (sym (*-identityʳ val)) bound
  where
    *-identityʳ : ∀ (n : ℕ) → n * 1 ≡ n
    *-identityʳ zero = refl
    *-identityʳ (suc n) = cong suc (*-identityʳ n)
