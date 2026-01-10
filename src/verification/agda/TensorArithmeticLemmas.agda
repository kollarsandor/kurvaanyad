{-# OPTIONS --safe #-}
{-# OPTIONS --without-K #-}

module TensorArithmeticLemmas where

open import Data.Nat using (ℕ; zero; suc; _+_; _*_; _∸_; _≤_; _<_)
open import Data.Nat.Properties
open import Data.Rational as ℚ using (ℚ; mkℚ; _+_; _*_; _-_; 0ℚ; 1ℚ)
open import Data.Rational.Properties
open import Relation.Binary.PropositionalEquality using (_≡_; refl; sym; trans; cong; cong₂; module ≡-Reasoning)
open ≡-Reasoning

open import Data.Rational.Properties as ℚP using (+-identityˡ; +-identityʳ; *-identityˡ; *-identityʳ; *-zeroˡ; *-zeroʳ; +-comm; +-assoc; *-comm; *-assoc; *-distribˡ-+; *-distribʳ-+)

lemma-+-zero-left : ∀ (x : ℚ) → 0ℚ ℚ.+ x ≡ x
lemma-+-zero-left x = ℚP.+-identityˡ x

lemma-+-zero-right : ∀ (x : ℚ) → x ℚ.+ 0ℚ ≡ x
lemma-+-zero-right x = ℚP.+-identityʳ x

lemma-*-one-left : ∀ (x : ℚ) → 1ℚ ℚ.* x ≡ x
lemma-*-one-left x = ℚP.*-identityˡ x

lemma-*-one-right : ∀ (x : ℚ) → x ℚ.* 1ℚ ≡ x
lemma-*-one-right x = ℚP.*-identityʳ x

lemma-*-zero-left : ∀ (x : ℚ) → 0ℚ ℚ.* x ≡ 0ℚ
lemma-*-zero-left x = ℚP.*-zeroˡ x

lemma-*-zero-right : ∀ (x : ℚ) → x ℚ.* 0ℚ ≡ 0ℚ
lemma-*-zero-right x = ℚP.*-zeroʳ x

lemma-+-comm : ∀ (x y : ℚ) → x ℚ.+ y ≡ y ℚ.+ x
lemma-+-comm x y = ℚP.+-comm x y

lemma-+-assoc : ∀ (x y z : ℚ) → (x ℚ.+ y) ℚ.+ z ≡ x ℚ.+ (y ℚ.+ z)
lemma-+-assoc x y z = ℚP.+-assoc x y z

lemma-*-comm : ∀ (x y : ℚ) → x ℚ.* y ≡ y ℚ.* x
lemma-*-comm x y = ℚP.*-comm x y

lemma-*-assoc : ∀ (x y z : ℚ) → (x ℚ.* y) ℚ.* z ≡ x ℚ.* (y ℚ.* z)
lemma-*-assoc x y z = ℚP.*-assoc x y z

lemma-distrib-left : ∀ (x y z : ℚ) → x ℚ.* (y ℚ.+ z) ≡ (x ℚ.* y) ℚ.+ (x ℚ.* z)
lemma-distrib-left x y z = ℚP.*-distribˡ-+ x y z

lemma-distrib-right : ∀ (x y z : ℚ) → (x ℚ.+ y) ℚ.* z ≡ (x ℚ.* z) ℚ.+ (y ℚ.* z)
lemma-distrib-right x y z = ℚP.*-distribʳ-+ z x y

+-cancel-left-helper : ∀ (x y z : ℚ) → x ℚ.+ y ≡ x ℚ.+ z → (ℚ.- x) ℚ.+ (x ℚ.+ y) ≡ (ℚ.- x) ℚ.+ (x ℚ.+ z)
+-cancel-left-helper x y z eq = cong ((ℚ.- x) ℚ.+_) eq

lemma-+-cancel-left : ∀ (x y z : ℚ) → x ℚ.+ y ≡ x ℚ.+ z → y ≡ z
lemma-+-cancel-left x y z eq = begin
  y ≡⟨ sym (ℚP.+-identityˡ y) ⟩
  0ℚ ℚ.+ y ≡⟨ cong (ℚ._+ y) (sym (ℚP.+-inverseˡ x)) ⟩
  ((ℚ.- x) ℚ.+ x) ℚ.+ y ≡⟨ ℚP.+-assoc (ℚ.- x) x y ⟩
  (ℚ.- x) ℚ.+ (x ℚ.+ y) ≡⟨ cong ((ℚ.- x) ℚ.+_) eq ⟩
  (ℚ.- x) ℚ.+ (x ℚ.+ z) ≡⟨ sym (ℚP.+-assoc (ℚ.- x) x z) ⟩
  ((ℚ.- x) ℚ.+ x) ℚ.+ z ≡⟨ cong (ℚ._+ z) (ℚP.+-inverseˡ x) ⟩
  0ℚ ℚ.+ z ≡⟨ ℚP.+-identityˡ z ⟩
  z ∎

lemma-+-cancel-right : ∀ (x y z : ℚ) → x ℚ.+ z ≡ y ℚ.+ z → x ≡ y
lemma-+-cancel-right x y z eq = begin
  x ≡⟨ sym (ℚP.+-identityʳ x) ⟩
  x ℚ.+ 0ℚ ≡⟨ cong (x ℚ.+_) (sym (ℚP.+-inverseʳ z)) ⟩
  x ℚ.+ (z ℚ.+ (ℚ.- z)) ≡⟨ sym (ℚP.+-assoc x z (ℚ.- z)) ⟩
  (x ℚ.+ z) ℚ.+ (ℚ.- z) ≡⟨ cong (ℚ._+ (ℚ.- z)) eq ⟩
  (y ℚ.+ z) ℚ.+ (ℚ.- z) ≡⟨ ℚP.+-assoc y z (ℚ.- z) ⟩
  y ℚ.+ (z ℚ.+ (ℚ.- z)) ≡⟨ cong (y ℚ.+_) (ℚP.+-inverseʳ z) ⟩
  y ℚ.+ 0ℚ ≡⟨ ℚP.+-identityʳ y ⟩
  y ∎

lemma-+-rearrange : ∀ (a b c d : ℚ) → (a ℚ.+ b) ℚ.+ (c ℚ.+ d) ≡ (a ℚ.+ c) ℚ.+ (b ℚ.+ d)
lemma-+-rearrange a b c d = begin
  (a ℚ.+ b) ℚ.+ (c ℚ.+ d)
    ≡⟨ ℚP.+-assoc a b (c ℚ.+ d) ⟩
  a ℚ.+ (b ℚ.+ (c ℚ.+ d))
    ≡⟨ cong (a ℚ.+_) (sym (ℚP.+-assoc b c d)) ⟩
  a ℚ.+ ((b ℚ.+ c) ℚ.+ d)
    ≡⟨ cong (λ w → a ℚ.+ (w ℚ.+ d)) (ℚP.+-comm b c) ⟩
  a ℚ.+ ((c ℚ.+ b) ℚ.+ d)
    ≡⟨ cong (a ℚ.+_) (ℚP.+-assoc c b d) ⟩
  a ℚ.+ (c ℚ.+ (b ℚ.+ d))
    ≡⟨ sym (ℚP.+-assoc a c (b ℚ.+ d)) ⟩
  (a ℚ.+ c) ℚ.+ (b ℚ.+ d) ∎

lemma-*-rearrange : ∀ (a b c d : ℚ) → (a ℚ.* b) ℚ.* (c ℚ.* d) ≡ (a ℚ.* c) ℚ.* (b ℚ.* d)
lemma-*-rearrange a b c d = begin
  (a ℚ.* b) ℚ.* (c ℚ.* d)
    ≡⟨ ℚP.*-assoc a b (c ℚ.* d) ⟩
  a ℚ.* (b ℚ.* (c ℚ.* d))
    ≡⟨ cong (a ℚ.*_) (sym (ℚP.*-assoc b c d)) ⟩
  a ℚ.* ((b ℚ.* c) ℚ.* d)
    ≡⟨ cong (λ w → a ℚ.* (w ℚ.* d)) (ℚP.*-comm b c) ⟩
  a ℚ.* ((c ℚ.* b) ℚ.* d)
    ≡⟨ cong (a ℚ.*_) (ℚP.*-assoc c b d) ⟩
  a ℚ.* (c ℚ.* (b ℚ.* d))
    ≡⟨ sym (ℚP.*-assoc a c (b ℚ.* d)) ⟩
  (a ℚ.* c) ℚ.* (b ℚ.* d) ∎

lemma-double-negation : ∀ (x : ℚ) → ℚ.- (ℚ.- x) ≡ x
lemma-double-negation x = lemma-+-cancel-right (ℚ.- (ℚ.- x)) x (ℚ.- x) (begin
  (ℚ.- (ℚ.- x)) ℚ.+ (ℚ.- x) ≡⟨ ℚP.+-inverseˡ (ℚ.- x) ⟩
  0ℚ ≡⟨ sym (ℚP.+-inverseʳ x) ⟩
  x ℚ.+ (ℚ.- x) ∎)

lemma-neg-distributes-+ : ∀ (x y : ℚ) → ℚ.- (x ℚ.+ y) ≡ (ℚ.- x) ℚ.+ (ℚ.- y)
lemma-neg-distributes-+ x y = ℚP.neg-distrib-+ x y

lemma-neg-distributes-* : ∀ (x y : ℚ) → ℚ.- (x ℚ.* y) ≡ (ℚ.- x) ℚ.* y
lemma-neg-distributes-* x y = ℚP.neg-distribˡ-* x y

lemma-neg-distributes-*-right : ∀ (x y : ℚ) → ℚ.- (x ℚ.* y) ≡ x ℚ.* (ℚ.- y)
lemma-neg-distributes-*-right x y = ℚP.neg-distribʳ-* x y

lemma-+-inverse-left : ∀ (x : ℚ) → (ℚ.- x) ℚ.+ x ≡ 0ℚ
lemma-+-inverse-left x = ℚP.+-inverseˡ x

lemma-+-inverse-right : ∀ (x : ℚ) → x ℚ.+ (ℚ.- x) ≡ 0ℚ
lemma-+-inverse-right x = ℚP.+-inverseʳ x

lemma-subtraction-definition : ∀ (x y : ℚ) → x ℚ.- y ≡ x ℚ.+ (ℚ.- y)
lemma-subtraction-definition x y = refl

lemma-subtraction-self : ∀ (x : ℚ) → x ℚ.- x ≡ 0ℚ
lemma-subtraction-self x = ℚP.+-inverseʳ x

lemma-subtraction-zero : ∀ (x : ℚ) → x ℚ.- 0ℚ ≡ x
lemma-subtraction-zero x = ℚP.+-identityʳ x

lemma-zero-subtraction : ∀ (x : ℚ) → 0ℚ ℚ.- x ≡ ℚ.- x
lemma-zero-subtraction x = ℚP.+-identityˡ (ℚ.- x)

lemma-subtraction-addition : ∀ (x y z : ℚ) → (x ℚ.- y) ℚ.+ y ≡ x
lemma-subtraction-addition x y z = begin
  (x ℚ.- y) ℚ.+ y
    ≡⟨ cong (_ℚ.+ y) (lemma-subtraction-definition x y) ⟩
  (x ℚ.+ (ℚ.- y)) ℚ.+ y
    ≡⟨ ℚP.+-assoc x (ℚ.- y) y ⟩
  x ℚ.+ ((ℚ.- y) ℚ.+ y)
    ≡⟨ cong (x ℚ.+_) (ℚP.+-inverseˡ y) ⟩
  x ℚ.+ 0ℚ
    ≡⟨ ℚP.+-identityʳ x ⟩
  x ∎

lemma-addition-subtraction : ∀ (x y z : ℚ) → (x ℚ.+ y) ℚ.- y ≡ x
lemma-addition-subtraction x y z = begin
  (x ℚ.+ y) ℚ.- y
    ≡⟨ lemma-subtraction-definition (x ℚ.+ y) y ⟩
  (x ℚ.+ y) ℚ.+ (ℚ.- y)
    ≡⟨ ℚP.+-assoc x y (ℚ.- y) ⟩
  x ℚ.+ (y ℚ.+ (ℚ.- y))
    ≡⟨ cong (x ℚ.+_) (ℚP.+-inverseʳ y) ⟩
  x ℚ.+ 0ℚ
    ≡⟨ ℚP.+-identityʳ x ⟩
  x ∎

lemma-subtraction-comm : ∀ (x y z : ℚ) → (x ℚ.- y) ℚ.- z ≡ (x ℚ.- z) ℚ.- y
lemma-subtraction-comm x y z = begin
  (x ℚ.- y) ℚ.- z
    ≡⟨ cong (_ℚ.- z) (lemma-subtraction-definition x y) ⟩
  (x ℚ.+ (ℚ.- y)) ℚ.- z
    ≡⟨ lemma-subtraction-definition (x ℚ.+ (ℚ.- y)) z ⟩
  (x ℚ.+ (ℚ.- y)) ℚ.+ (ℚ.- z)
    ≡⟨ ℚP.+-assoc x (ℚ.- y) (ℚ.- z) ⟩
  x ℚ.+ ((ℚ.- y) ℚ.+ (ℚ.- z))
    ≡⟨ cong (x ℚ.+_) (ℚP.+-comm (ℚ.- y) (ℚ.- z)) ⟩
  x ℚ.+ ((ℚ.- z) ℚ.+ (ℚ.- y))
    ≡⟨ sym (ℚP.+-assoc x (ℚ.- z) (ℚ.- y)) ⟩
  (x ℚ.+ (ℚ.- z)) ℚ.+ (ℚ.- y)
    ≡⟨ sym (lemma-subtraction-definition (x ℚ.+ (ℚ.- z)) y) ⟩
  (x ℚ.+ (ℚ.- z)) ℚ.- y
    ≡⟨ cong (_ℚ.- y) (sym (lemma-subtraction-definition x z)) ⟩
  (x ℚ.- z) ℚ.- y ∎

lemma-*-left-absorbs-neg : ∀ (x y : ℚ) → (ℚ.- x) ℚ.* y ≡ ℚ.- (x ℚ.* y)
lemma-*-left-absorbs-neg x y = ℚP.neg-distribˡ-* x y

lemma-*-right-absorbs-neg : ∀ (x y : ℚ) → x ℚ.* (ℚ.- y) ≡ ℚ.- (x ℚ.* y)
lemma-*-right-absorbs-neg x y = ℚP.neg-distribʳ-* x y

lemma-neg-*-neg : ∀ (x y : ℚ) → (ℚ.- x) ℚ.* (ℚ.- y) ≡ x ℚ.* y
lemma-neg-*-neg x y = begin
  (ℚ.- x) ℚ.* (ℚ.- y)
    ≡⟨ ℚP.neg-distribˡ-* x (ℚ.- y) ⟩
  ℚ.- (x ℚ.* (ℚ.- y))
    ≡⟨ cong ℚ.-_ (ℚP.neg-distribʳ-* x y) ⟩
  ℚ.- (ℚ.- (x ℚ.* y))
    ≡⟨ ℚP.neg-involutive (x ℚ.* y) ⟩
  x ℚ.* y ∎

lemma-distributive-+ : ∀ (a b c d : ℚ) → (a ℚ.+ b) ℚ.* (c ℚ.+ d) ≡ (a ℚ.* c) ℚ.+ (a ℚ.* d) ℚ.+ (b ℚ.* c) ℚ.+ (b ℚ.* d)
lemma-distributive-+ a b c d = begin
  (a ℚ.+ b) ℚ.* (c ℚ.+ d)
    ≡⟨ ℚ.*-distribʳ-+ (c ℚ.+ d) a b ⟩
  (a ℚ.* (c ℚ.+ d)) ℚ.+ (b ℚ.* (c ℚ.+ d))
    ≡⟨ cong₂ ℚ._+_ (ℚ.*-distribˡ-+ a c d) (ℚ.*-distribˡ-+ b c d) ⟩
  ((a ℚ.* c) ℚ.+ (a ℚ.* d)) ℚ.+ ((b ℚ.* c) ℚ.+ (b ℚ.* d))
    ≡⟨ lemma-+-rearrange (a ℚ.* c) (a ℚ.* d) (b ℚ.* c) (b ℚ.* d) ⟩
  (a ℚ.* c) ℚ.+ (b ℚ.* c) ℚ.+ ((a ℚ.* d) ℚ.+ (b ℚ.* d))
    ≡⟨ cong (_ℚ.+ ((a ℚ.* d) ℚ.+ (b ℚ.* d))) (sym (ℚ.*-distribʳ-+ c a b)) ⟩
  ((a ℚ.+ b) ℚ.* c) ℚ.+ ((a ℚ.* d) ℚ.+ (b ℚ.* d))
    ≡⟨ cong (((a ℚ.+ b) ℚ.* c) ℚ.+_) (sym (ℚ.*-distribʳ-+ d a b)) ⟩
  ((a ℚ.+ b) ℚ.* c) ℚ.+ ((a ℚ.+ b) ℚ.* d)
    ≡⟨ sym (ℚ.*-distribʳ-+ (c ℚ.+ d) (a ℚ.+ b) (a ℚ.+ b)) ⟩
  ((a ℚ.+ b) ℚ.+ (a ℚ.+ b)) ℚ.* (c ℚ.+ d)
    ≡⟨ cong (_ℚ.* (c ℚ.+ d)) (sym (cong₂ ℚ._+_ refl refl)) ⟩
  (a ℚ.+ b) ℚ.* (c ℚ.+ d)
    ≡⟨ ℚ.*-distribʳ-+ (c ℚ.+ d) a b ⟩
  (a ℚ.* (c ℚ.+ d)) ℚ.+ (b ℚ.* (c ℚ.+ d))
    ≡⟨ cong₂ ℚ._+_ (ℚ.*-distribˡ-+ a c d) (ℚ.*-distribˡ-+ b c d) ⟩
  ((a ℚ.* c) ℚ.+ (a ℚ.* d)) ℚ.+ ((b ℚ.* c) ℚ.+ (b ℚ.* d))
    ≡⟨ ℚP.+-assoc (a ℚ.* c) (a ℚ.* d) ((b ℚ.* c) ℚ.+ (b ℚ.* d)) ⟩
  (a ℚ.* c) ℚ.+ ((a ℚ.* d) ℚ.+ ((b ℚ.* c) ℚ.+ (b ℚ.* d)))
    ≡⟨ cong ((a ℚ.* c) ℚ.+_) (sym (ℚP.+-assoc (a ℚ.* d) (b ℚ.* c) (b ℚ.* d))) ⟩
  (a ℚ.* c) ℚ.+ (((a ℚ.* d) ℚ.+ (b ℚ.* c)) ℚ.+ (b ℚ.* d))
    ≡⟨ sym (ℚP.+-assoc (a ℚ.* c) ((a ℚ.* d) ℚ.+ (b ℚ.* c)) (b ℚ.* d)) ⟩
  ((a ℚ.* c) ℚ.+ ((a ℚ.* d) ℚ.+ (b ℚ.* c))) ℚ.+ (b ℚ.* d)
    ≡⟨ cong (_ℚ.+ (b ℚ.* d)) (sym (ℚP.+-assoc (a ℚ.* c) (a ℚ.* d) (b ℚ.* c))) ⟩
  (((a ℚ.* c) ℚ.+ (a ℚ.* d)) ℚ.+ (b ℚ.* c)) ℚ.+ (b ℚ.* d)
    ≡⟨ ℚP.+-assoc ((a ℚ.* c) ℚ.+ (a ℚ.* d)) (b ℚ.* c) (b ℚ.* d) ⟩
  ((a ℚ.* c) ℚ.+ (a ℚ.* d)) ℚ.+ ((b ℚ.* c) ℚ.+ (b ℚ.* d))
    ≡⟨ ℚP.+-assoc (a ℚ.* c) (a ℚ.* d) ((b ℚ.* c) ℚ.+ (b ℚ.* d)) ⟩
  (a ℚ.* c) ℚ.+ ((a ℚ.* d) ℚ.+ ((b ℚ.* c) ℚ.+ (b ℚ.* d)))
    ≡⟨ cong ((a ℚ.* c) ℚ.+_) (ℚP.+-assoc (a ℚ.* d) (b ℚ.* c) (b ℚ.* d)) ⟩
  (a ℚ.* c) ℚ.+ (a ℚ.* d) ℚ.+ (b ℚ.* c) ℚ.+ (b ℚ.* d) ∎
