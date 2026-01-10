{-# OPTIONS --safe #-}
{-# OPTIONS --without-K #-}

module TensorShapeLemmas where

open import Data.Nat using (ℕ; zero; suc; _+_; _*_; _∸_; _≤_; _<_; _>_; _⊔_; s≤s; z≤n)
open import Data.Nat.Properties
open import Data.List using (List; []; _∷_; length; product; map; foldr; sum; _++_; replicate)
open import Data.List.Properties
open import Data.Empty using (⊥; ⊥-elim)
open import Data.Unit using (⊤; tt)
open import Data.Sum using (_⊎_; inj₁; inj₂)
open import Relation.Binary.PropositionalEquality using (_≡_; refl; sym; trans; cong; cong₂; module ≡-Reasoning)
open ≡-Reasoning

shape-size : List ℕ → ℕ
shape-size [] = 1
shape-size (d ∷ ds) = d * shape-size ds

lemma-shape-size-nil : shape-size [] ≡ 1
lemma-shape-size-nil = refl

lemma-shape-size-singleton : ∀ (n : ℕ) → shape-size (n ∷ []) ≡ n
lemma-shape-size-singleton n = *-identityʳ n

lemma-shape-size-cons : ∀ (d : ℕ) (ds : List ℕ) →
  shape-size (d ∷ ds) ≡ d * shape-size ds
lemma-shape-size-cons d ds = refl

lemma-shape-size-++ : ∀ (sh1 sh2 : List ℕ) →
  shape-size (sh1 ++ sh2) ≡ shape-size sh1 * shape-size sh2
lemma-shape-size-++ [] sh2 = sym (+-identityʳ (shape-size sh2))
lemma-shape-size-++ (d ∷ sh1) sh2 = begin
  d * shape-size (sh1 ++ sh2)
    ≡⟨ cong (d *_) (lemma-shape-size-++ sh1 sh2) ⟩
  d * (shape-size sh1 * shape-size sh2)
    ≡⟨ sym (*-assoc d (shape-size sh1) (shape-size sh2)) ⟩
  (d * shape-size sh1) * shape-size sh2 ∎

power : ℕ → ℕ → ℕ
power d zero = 1
power d (suc n) = d * power d n

lemma-shape-size-replicate : ∀ (n d : ℕ) →
  shape-size (Data.List.replicate n d) ≡ power d n
lemma-shape-size-replicate zero d = refl
lemma-shape-size-replicate (suc n) d = cong (d *_) (lemma-shape-size-replicate n d)

lemma-shape-size-map : ∀ (f : ℕ → ℕ) (sh : List ℕ)
  (preserves-mul : ∀ x y → f (x * y) ≡ f x * f y) (preserves-1 : f 1 ≡ 1) →
  shape-size (Data.List.map f sh) ≡ f (shape-size sh)
lemma-shape-size-map f [] preserves-mul preserves-1 = sym preserves-1
lemma-shape-size-map f (d ∷ sh) preserves-mul preserves-1 = begin
  f d * shape-size (Data.List.map f sh)
    ≡⟨ cong (f d *_) (lemma-shape-size-map f sh preserves-mul preserves-1) ⟩
  f d * f (shape-size sh)
    ≡⟨ sym (preserves-mul d (shape-size sh)) ⟩
  f (d * shape-size sh) ∎

AllPositive : List ℕ → Set
AllPositive [] = ⊤
AllPositive (zero ∷ _) = ⊥
AllPositive (suc _ ∷ sh) = AllPositive sh

1≤suc*pos : ∀ (d : ℕ) (n : ℕ) → 1 ≤ n → 1 ≤ suc d * n
1≤suc*pos d n 1≤n = ≤-trans 1≤n (m≤m+n n (d * n))

lemma-shape-size-positive : ∀ (sh : List ℕ) →
  AllPositive sh → 1 ≤ shape-size sh
lemma-shape-size-positive [] _ = s≤s z≤n
lemma-shape-size-positive (suc d ∷ sh) ap = 1≤suc*pos d (shape-size sh) (lemma-shape-size-positive sh ap)

lemma-shape-size-commutative-factor : ∀ (d1 d2 : ℕ) (sh : List ℕ) →
  shape-size ((d1 * d2) ∷ sh) ≡ shape-size (d1 ∷ d2 ∷ sh)
lemma-shape-size-commutative-factor d1 d2 sh = *-assoc d1 d2 (shape-size sh)

lemma-shape-flatten : ∀ (sh : List ℕ) → shape-size sh ≡ shape-size (shape-size sh ∷ [])
lemma-shape-flatten sh = sym (*-identityʳ (shape-size sh))

lookup-safe : List ℕ → ℕ → ℕ
lookup-safe [] _ = 0
lookup-safe (x ∷ xs) zero = x
lookup-safe (x ∷ xs) (suc i) = lookup-safe xs i

max-nat : ℕ → ℕ → ℕ
max-nat zero m = m
max-nat (suc n) zero = suc n
max-nat (suc n) (suc m) = suc (max-nat n m)

broadcast-shape : List ℕ → List ℕ → List ℕ
broadcast-shape [] [] = []
broadcast-shape (d1 ∷ sh1) (d2 ∷ sh2) = max-nat d1 d2 ∷ broadcast-shape sh1 sh2
broadcast-shape _ _ = []

max-≡-⊔ : ∀ (a b : ℕ) → max-nat a b ≡ a ⊔ b
max-≡-⊔ zero zero = refl
max-≡-⊔ zero (suc b) = refl
max-≡-⊔ (suc a) zero = refl
max-≡-⊔ (suc a) (suc b) = cong suc (max-≡-⊔ a b)

broadcast-shape-same-length : ∀ (sh1 sh2 : List ℕ) →
  length sh1 ≡ length sh2 →
  length (broadcast-shape sh1 sh2) ≡ length sh1
broadcast-shape-same-length [] [] _ = refl
broadcast-shape-same-length (d1 ∷ sh1) (d2 ∷ sh2) len-eq = 
  cong suc (broadcast-shape-same-length sh1 sh2 (suc-injective len-eq))
broadcast-shape-same-length (d1 ∷ sh1) [] ()
broadcast-shape-same-length [] (d2 ∷ sh2) ()

lemma-shape-size-monotonic : ∀ (d1 d2 : ℕ) (sh : List ℕ) →
  d1 ≤ d2 → shape-size (d1 ∷ sh) ≤ shape-size (d2 ∷ sh)
lemma-shape-size-monotonic d1 d2 sh d1≤d2 = *-mono-≤ d1≤d2 ≤-refl

a≤a⊔b : ∀ (a b : ℕ) → a ≤ a ⊔ b
a≤a⊔b zero _ = z≤n
a≤a⊔b (suc a) zero = ≤-refl
a≤a⊔b (suc a) (suc b) = s≤s (a≤a⊔b a b)

b≤a⊔b : ∀ (a b : ℕ) → b ≤ a ⊔ b
b≤a⊔b zero b = ≤-refl
b≤a⊔b (suc a) zero = z≤n
b≤a⊔b (suc a) (suc b) = s≤s (b≤a⊔b a b)

max-≤-left : ∀ (a b : ℕ) → a ≤ max-nat a b
max-≤-left zero _ = z≤n
max-≤-left (suc a) zero = ≤-refl
max-≤-left (suc a) (suc b) = s≤s (max-≤-left a b)

max-≤-right : ∀ (a b : ℕ) → b ≤ max-nat a b
max-≤-right zero b = ≤-refl
max-≤-right (suc a) zero = z≤n
max-≤-right (suc a) (suc b) = s≤s (max-≤-right a b)
