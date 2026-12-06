;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import :clan/poo/object
        (only-in :std/list/list filter-map)
        "semantic/org-native-scan.ss")
(export org-agenda-occurrences)

(def (single-part (values : :list))
  (and (pair? values) (null? (cdr values)) (string->number (car values))))

;; Orgize owns parsing. Convert its single local timestamp with the host's
;; admitted offset. Ambiguous, recurring and date-only entries stay unarmed.
(def (due timestamp (offset : :integer))
  (let ((year (single-part (.ref timestamp 'years)))
        (month (single-part (.ref timestamp 'months)))
        (day (single-part (.ref timestamp 'days)))
        (hour (single-part (.ref timestamp 'hours)))
        (minute (single-part (.ref timestamp 'minutes))))
    (def (leaps y) (using (y : :fixnum)
        (- (+ (quotient y 4) (quotient y 400)) (quotient y 100))))
    (and (not (.ref timestamp 'has-repeater?))
         (not (.ref timestamp 'has-range?))
         (not (.ref timestamp 'has-time-range?))
         (not (.ref timestamp 'has-delay?))
         (andmap exact-integer? (list year month day hour minute))
         (<= 1970 year 9999) (<= 1 month 12) (<= 0 hour 23) (<= 0 minute 59)
         (let* ((lengths (list 31 (+ 28 (- (leaps year) (leaps (- year 1))))
                               31 30 31 30 31 31 30 31 30 31))
                (before-month (let loop ((left (- month 1)) (days lengths) (sum 0))
                                (if (zero? left) sum
                                  (loop (- left 1) (cdr days) (+ sum (car days)))))))
           (and (<= 1 day (list-ref lengths (- month 1)))
                (- (+ (* 86400 (+ (* (- year 1970) 365)
                                   (- (leaps (- year 1)) (leaps 1969)) before-month (- day 1)))
                      (* 3600 hour) (* 60 minute))
                   (* 60 offset)))))))

(def (org-agenda-occurrences source (offset : :integer))
  (let-values (((headlines _all-props _root-props) (org-scan-headlines source)))
    (let ((ids (make-hash-table))
          (occurrences-rev '()))
      (for-each
       (lambda (row)
         (let ((id (org-prop-ref (.ref row 'properties) "ID")))
           (when id
             (when (hash-get ids id) (error "Duplicate Org agenda ID" id))
             (hash-put! ids id #t))
           (when (and id (equal? (.ref row 'todo-type) "todo"))
             (for-each
              (lambda (plan)
                (let* ((keys (.ref plan 'keys))
                       (children (.ref plan 'timestamps))
                       (at (and (= (length keys) (length children))
                                (let loop ((ks keys) (cs children))
                                  (and (pair? ks)
                                       (if (string-ci=? (car ks) "SCHEDULED")
                                         (due (car cs) offset)
                                         (loop (cdr ks) (cdr cs))))))))
                  (when at
                    (set! occurrences-rev
                      (cons (.o identity: id due: at) occurrences-rev)))))
              (.ref row 'plannings)))))
       headlines)
      (reverse occurrences-rev))))
