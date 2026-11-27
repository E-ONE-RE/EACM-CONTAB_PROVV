*"* use this source file for your ABAP unit test classes
"Fake dell'interfaccia rilasciata: nessun lock reale o contabilizzazione.
CLASS lcl_fake_lock DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES if_abap_lock_object.
    DATA busy TYPE abap_bool.
    DATA fail_acquire TYPE abap_bool.
    DATA fail_release TYPE abap_bool.
    DATA enqueue_count TYPE i.
    DATA dequeue_count TYPE i.
    DATA enqueue_scope TYPE if_abap_lock_object=>tv_scope.
    DATA dequeue_scope TYPE if_abap_lock_object=>tv_scope.
    DATA enqueue_wait TYPE if_abap_lock_object=>tv_wait.
    DATA dequeue_sync TYPE if_abap_lock_object=>tv_synchronous.
    DATA mode TYPE if_abap_lock_object=>tv_mode.
    DATA table_name TYPE if_abap_lock_object=>tv_table_name.
ENDCLASS.
CLASS lcl_fake_lock IMPLEMENTATION.
  METHOD if_abap_lock_object~enqueue.
    enqueue_count += 1.
    enqueue_scope = _scope.
    enqueue_wait = _wait.
    "La collezione dell'API e HASHED: nessun accesso per indice.
    cl_abap_unit_assert=>assert_equals(
      act = lines( it_table_mode ) exp = 1
      msg = 'Il guard deve richiedere il lock su una sola tabella.' ).
    LOOP AT it_table_mode INTO DATA(ls_table_mode).
      mode = ls_table_mode-mode.
      table_name = ls_table_mode-table_name.
      EXIT.
    ENDLOOP.
    IF fail_acquire = abap_true.
      RAISE EXCEPTION TYPE cx_abap_lock_failure.
    ENDIF.
    IF busy = abap_true.
      RAISE EXCEPTION TYPE cx_abap_foreign_lock.
    ENDIF.
  ENDMETHOD.
  METHOD if_abap_lock_object~dequeue.
    dequeue_count += 1.
    dequeue_scope = _scope.
    dequeue_sync = _synchronous.
    IF fail_release = abap_true.
      RAISE EXCEPTION TYPE cx_abap_lock_failure.
    ENDIF.
  ENDMETHOD.
ENDCLASS.

CLASS ltc_run_lock DEFINITION DEFERRED.
CLASS /eacm/cl_posting_run_lock DEFINITION LOCAL FRIENDS ltc_run_lock.
CLASS ltc_run_lock DEFINITION FINAL FOR TESTING
  DURATION SHORT RISK LEVEL HARMLESS.
  PUBLIC SECTION.
    "Letti dalle TEST-INJECTION nel contesto della classe produttiva.
    CLASS-DATA fake TYPE REF TO lcl_fake_lock.
    CLASS-DATA last_name TYPE if_abap_lock_object=>tv_name.
  PRIVATE SECTION.
    METHODS setup.
    METHODS teardown.
    METHODS scope_and_release FOR TESTING RAISING cx_static_check.
    METHODS busy_keeps_owner FOR TESTING RAISING cx_static_check.
    METHODS nested_worker_rejected FOR TESTING RAISING cx_static_check.
    METHODS distinct_processes FOR TESTING RAISING cx_static_check.
    METHODS technical_failure FOR TESTING RAISING cx_static_check.
    METHODS release_failure FOR TESTING RAISING cx_static_check.
    METHODS invalid_process FOR TESTING RAISING cx_static_check.
ENDCLASS.
CLASS ltc_run_lock IMPLEMENTATION.
  METHOD setup.
    fake = NEW #( ).
    CLEAR: last_name, /eacm/cl_posting_run_lock=>gt_held.
  ENDMETHOD.
  METHOD teardown.
    CLEAR /eacm/cl_posting_run_lock=>gt_held.
  ENDMETHOD.

  METHOD scope_and_release.
    TEST-INJECTION create_posting_lock.
      mo_lock = ltc_run_lock=>fake.
      ltc_run_lock=>last_name = lv_name.
    END-TEST-INJECTION.
    DATA(lo_guard) = NEW /eacm/cl_posting_run_lock( 'MTE' ).
    cl_abap_unit_assert=>assert_true( act = lo_guard->acquire( ) ).
    cl_abap_unit_assert=>assert_equals( act = last_name exp = '/EACM/EMTE_JOB' ).
    cl_abap_unit_assert=>assert_equals( act = fake->enqueue_scope exp = '1' ).
    cl_abap_unit_assert=>assert_equals( act = fake->enqueue_wait exp = abap_false ).
    cl_abap_unit_assert=>assert_equals( act = fake->mode exp = 'X' ).
    cl_abap_unit_assert=>assert_equals( act = fake->table_name exp = '/EACM/JOB_MTE' ).
    cl_abap_unit_assert=>assert_true( act = /eacm/cl_posting_run_lock=>is_held( 'MTE' ) ).
    lo_guard->release( ).
    lo_guard->release( ).
    cl_abap_unit_assert=>assert_equals( act = fake->dequeue_count exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = fake->dequeue_scope exp = '1' ).
    cl_abap_unit_assert=>assert_equals( act = fake->dequeue_sync exp = abap_true ).
    cl_abap_unit_assert=>assert_false( act = /eacm/cl_posting_run_lock=>is_held( 'MTE' ) ).
  ENDMETHOD.

  METHOD busy_keeps_owner.
    TEST-INJECTION create_posting_lock.
      mo_lock = ltc_run_lock=>fake.
    END-TEST-INJECTION.
    fake->busy = abap_true.
    DATA(lo_guard) = NEW /eacm/cl_posting_run_lock( 'MTE' ).
    cl_abap_unit_assert=>assert_false( act = lo_guard->acquire( ) ).
    lo_guard->release( ).
    cl_abap_unit_assert=>assert_equals( act = fake->dequeue_count exp = 0 ).
    cl_abap_unit_assert=>assert_false( act = /eacm/cl_posting_run_lock=>is_held( 'MTE' ) ).
  ENDMETHOD.

  METHOD nested_worker_rejected.
    TEST-INJECTION create_posting_lock.
      mo_lock = ltc_run_lock=>fake.
    END-TEST-INJECTION.
    DATA(lo_owner) = NEW /eacm/cl_posting_run_lock( 'MTE' ).
    DATA(lo_other) = NEW /eacm/cl_posting_run_lock( 'MTE' ).
    cl_abap_unit_assert=>assert_true( act = lo_owner->acquire( ) ).
    cl_abap_unit_assert=>assert_false( act = lo_other->acquire( ) ).
    lo_other->release( ).
    cl_abap_unit_assert=>assert_equals( act = fake->enqueue_count exp = 1 ).
    cl_abap_unit_assert=>assert_equals( act = fake->dequeue_count exp = 0 ).
    cl_abap_unit_assert=>assert_true( act = /eacm/cl_posting_run_lock=>is_held( 'MTE' ) ).
    lo_owner->release( ).
  ENDMETHOD.

  METHOD distinct_processes.
    TEST-INJECTION create_posting_lock.
      mo_lock = ltc_run_lock=>fake.
      ltc_run_lock=>last_name = lv_name.
    END-TEST-INJECTION.
    DATA(lo_mte) = NEW /eacm/cl_posting_run_lock( 'MTE' ).
    DATA(lo_mde) = NEW /eacm/cl_posting_run_lock( 'MDE' ).
    cl_abap_unit_assert=>assert_true( act = lo_mte->acquire( ) ).
    cl_abap_unit_assert=>assert_true( act = lo_mde->acquire( ) ).
    cl_abap_unit_assert=>assert_equals( act = last_name exp = '/EACM/EMDE_JOB' ).
    cl_abap_unit_assert=>assert_equals( act = fake->table_name exp = '/EACM/JOB_MDE' ).
    lo_mte->release( ).
    cl_abap_unit_assert=>assert_false( act = /eacm/cl_posting_run_lock=>is_held( 'MTE' ) ).
    cl_abap_unit_assert=>assert_true( act = /eacm/cl_posting_run_lock=>is_held( 'MDE' ) ).
    lo_mde->release( ).
  ENDMETHOD.

  METHOD technical_failure.
    TEST-INJECTION create_posting_lock.
      mo_lock = ltc_run_lock=>fake.
    END-TEST-INJECTION.
    fake->fail_acquire = abap_true.
    DATA(lo_guard) = NEW /eacm/cl_posting_run_lock( 'MDE' ).
    TRY.
        lo_guard->acquire( ).
      CATCH /eacm/cx_eacm_posting.
        cl_abap_unit_assert=>assert_false( act = /eacm/cl_posting_run_lock=>is_held( 'MDE' ) ).
        cl_abap_unit_assert=>assert_equals( act = fake->dequeue_count exp = 0 ).
        RETURN.
    ENDTRY.
    cl_abap_unit_assert=>fail( msg = 'Errore tecnico non deve essere confuso con lock occupato.' ).
  ENDMETHOD.

  METHOD release_failure.
    TEST-INJECTION create_posting_lock.
      mo_lock = ltc_run_lock=>fake.
    END-TEST-INJECTION.
    DATA(lo_guard) = NEW /eacm/cl_posting_run_lock( 'MTE' ).
    cl_abap_unit_assert=>assert_true( act = lo_guard->acquire( ) ).
    fake->fail_release = abap_true.
    TRY.
        lo_guard->release( ).
      CATCH /eacm/cx_eacm_posting.
        cl_abap_unit_assert=>assert_true( act = /eacm/cl_posting_run_lock=>is_held( 'MTE' ) ).
        fake->fail_release = abap_false.
        lo_guard->release( ).
        RETURN.
    ENDTRY.
    cl_abap_unit_assert=>fail( msg = 'Un rilascio fallito deve essere segnalato.' ).
  ENDMETHOD.

  METHOD invalid_process.
    DATA(lo_guard) = NEW /eacm/cl_posting_run_lock( 'XXX' ).
    TRY.
        lo_guard->acquire( ).
      CATCH /eacm/cx_eacm_posting.
        RETURN.
    ENDTRY.
    cl_abap_unit_assert=>fail( msg = 'Un processo sconosciuto deve essere rifiutato.' ).
  ENDMETHOD.
ENDCLASS.


