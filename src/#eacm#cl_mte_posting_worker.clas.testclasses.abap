*"* use this source file for your ABAP unit test classes
"Tutti i confini sostituiti: nessun lock, SQL o posting reale.
CLASS ltc_worker_lock DEFINITION FINAL FOR TESTING
  DURATION SHORT RISK LEVEL HARMLESS.
  PUBLIC SECTION.
    "Contatori accessibili al codice delle TEST-INJECTION.
    CLASS-DATA work_count TYPE i.
    CLASS-DATA release_count TYPE i.
    CLASS-DATA error_release_count TYPE i.
    CLASS-DATA log_count TYPE i.
  PRIVATE SECTION.
    METHODS setup.
    METHODS busy_does_no_work FOR TESTING RAISING cx_static_check.
    METHODS success_releases FOR TESTING RAISING cx_static_check.
    METHODS failure_releases FOR TESTING RAISING cx_static_check.
    METHODS lock_failure_stops FOR TESTING RAISING cx_static_check.
ENDCLASS.
CLASS ltc_worker_lock IMPLEMENTATION.
  METHOD setup.
    CLEAR: work_count, release_count, error_release_count, log_count.
  ENDMETHOD.
  METHOD busy_does_no_work.
    TEST-INJECTION acquire_worker_lock.
      lv_acquired = abap_false.
    END-TEST-INJECTION.
    TEST-INJECTION execute_locked_pending.
      ltc_worker_lock=>work_count += 1.
    END-TEST-INJECTION.
    TEST-INJECTION release_worker_lock.
      ltc_worker_lock=>release_count += 1.
    END-TEST-INJECTION.
    TEST-INJECTION log_busy_worker.
      ltc_worker_lock=>log_count += 1.
    END-TEST-INJECTION.
    NEW /eacm/cl_mte_posting_worker( )->run_pending(
      IMPORTING ev_already_running = DATA(lv_busy) ev_message = DATA(lv_message) ).
    cl_abap_unit_assert=>assert_true( act = lv_busy ).
    cl_abap_unit_assert=>assert_char_cp( act = lv_message exp = '*gia in corso*' ).
    cl_abap_unit_assert=>assert_equals( act = work_count exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = release_count exp = 0 ).
    cl_abap_unit_assert=>assert_equals( act = log_count exp = 1 ).
  ENDMETHOD.
  METHOD success_releases.
    TEST-INJECTION acquire_worker_lock.
      lv_acquired = abap_true.
    END-TEST-INJECTION.
    TEST-INJECTION execute_locked_pending.
      ltc_worker_lock=>work_count += 1.
    END-TEST-INJECTION.
    TEST-INJECTION release_worker_lock.
      ltc_worker_lock=>release_count += 1.
    END-TEST-INJECTION.
    NEW /eacm/cl_mte_posting_worker( )->run_pending(
      IMPORTING ev_already_running = DATA(lv_busy) ).
    cl_abap_unit_assert=>assert_false( act = lv_busy ).
    cl_abap_unit_assert=>assert_equals( act = work_count exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = release_count exp = 1 ).
  ENDMETHOD.
  METHOD failure_releases.
    TEST-INJECTION acquire_worker_lock.
      lv_acquired = abap_true.
    END-TEST-INJECTION.
    TEST-INJECTION execute_locked_pending.
      RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
        EXPORTING iv_text = 'Errore worker simulato'.
    END-TEST-INJECTION.
    TEST-INJECTION release_worker_lock_on_error.
      ltc_worker_lock=>error_release_count += 1.
    END-TEST-INJECTION.
    TEST-INJECTION release_worker_lock.
      ltc_worker_lock=>release_count += 1.
    END-TEST-INJECTION.
    TRY.
        NEW /eacm/cl_mte_posting_worker( )->run_pending( ).
      CATCH cx_apj_rt_content.
        cl_abap_unit_assert=>assert_equals( act = error_release_count exp = 1 ).
        cl_abap_unit_assert=>assert_equals( act = release_count exp = 0 ).
        RETURN.
    ENDTRY.
    cl_abap_unit_assert=>fail( msg = 'Errore del worker deve essere propagato dopo il rilascio.' ).
  ENDMETHOD.
  METHOD lock_failure_stops.
    TEST-INJECTION acquire_worker_lock.
      RAISE EXCEPTION TYPE /eacm/cx_eacm_posting
        EXPORTING iv_text = 'Lock Object mancante'.
    END-TEST-INJECTION.
    TEST-INJECTION execute_locked_pending.
      ltc_worker_lock=>work_count += 1.
    END-TEST-INJECTION.
    TRY.
        NEW /eacm/cl_mte_posting_worker( )->run_pending( ).
      CATCH cx_apj_rt_content.
        cl_abap_unit_assert=>assert_equals( act = work_count exp = 0 ).
        RETURN.
    ENDTRY.
    cl_abap_unit_assert=>fail( msg = 'Senza lock valido non deve iniziare il lavoro.' ).
  ENDMETHOD.
ENDCLASS.

